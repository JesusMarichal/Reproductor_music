import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

enum _UpdateGateState { checking, ready, required }

/// Mantiene cerrada la app mientras Google Play informa de una versión nueva.
/// Las instalaciones que no provienen de Play no admiten su API de updates.
class RequiredUpdateGate extends StatefulWidget {
  const RequiredUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  State<RequiredUpdateGate> createState() => _RequiredUpdateGateState();
}

class _RequiredUpdateGateState extends State<RequiredUpdateGate>
    with WidgetsBindingObserver {
  _UpdateGateState _state = _UpdateGateState.checking;
  bool _checking = false;
  bool _updating = false;
  bool _autoPrompted = false;
  bool _immediateAllowed = false;
  String? _packageName;
  String? _message;
  Timer? _recheckTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recheckTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      unawaited(_checkForUpdate());
    });
    unawaited(_checkForUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recheckTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_updating) {
      unawaited(_checkForUpdate());
    }
  }

  Future<void> _checkForUpdate() async {
    if (_checking || _updating) return;
    if (defaultTargetPlatform != TargetPlatform.android) {
      if (mounted) setState(() => _state = _UpdateGateState.ready);
      return;
    }

    _checking = true;
    try {
      final info = await InAppUpdate.checkForUpdate().timeout(
        const Duration(seconds: 12),
      );
      if (!mounted) return;

      final required =
          info.updateAvailability == UpdateAvailability.updateAvailable ||
          info.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress;
      if (!required) {
        setState(() {
          _state = _UpdateGateState.ready;
          _message = null;
        });
        return;
      }

      setState(() {
        _state = _UpdateGateState.required;
        _packageName = info.packageName;
        _immediateAllowed = info.immediateUpdateAllowed;
        _message = info.immediateUpdateAllowed
            ? null
            : 'Google Play no permite iniciar la actualización desde la app. '
                  'Ábrela en Play Store.';
      });
      if (_immediateAllowed && !_autoPrompted) {
        _autoPrompted = true;
        unawaited(_startImmediateUpdate());
      }
    } catch (error) {
      debugPrint('No se pudo consultar Google Play: $error');
      if (!mounted) return;
      // Una actualización ya detectada sigue bloqueando aunque falle la red.
      setState(() {
        if (_state == _UpdateGateState.required) {
          _message = 'No se pudo consultar Google Play. Revisa tu conexión.';
        } else {
          _state = _UpdateGateState.ready;
        }
      });
    } finally {
      _checking = false;
    }
  }

  Future<void> _startImmediateUpdate() async {
    if (_updating || !_immediateAllowed) return;
    _updating = true;
    setState(() => _message = null);
    try {
      final result = await InAppUpdate.performImmediateUpdate();
      if (!mounted) return;
      if (result != AppUpdateResult.success) {
        setState(
          () => _message = result == AppUpdateResult.userDeniedUpdate
              ? 'Debes actualizar para seguir usando Kiss Music.'
              : 'No se pudo instalar la actualización. Inténtalo de nuevo.',
        );
      }
    } catch (error) {
      debugPrint('No se pudo iniciar la actualización: $error');
      if (mounted) {
        setState(
          () => _message =
              'No se pudo instalar la actualización. Inténtalo de nuevo.',
        );
      }
    } finally {
      _updating = false;
      if (mounted) unawaited(_checkForUpdate());
    }
  }

  Future<void> _openPlayStore() async {
    final packageName = _packageName;
    if (packageName == null || packageName.isEmpty) return;
    final uri = Uri.https('play.google.com', '/store/apps/details', {
      'id': packageName,
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      setState(() => _message = 'No se pudo abrir Google Play.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_state == _UpdateGateState.ready) return widget.child;

    final colors = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: _state == _UpdateGateState.checking
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.system_update_rounded,
                        size: 56,
                        color: colors.primary,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Actualización necesaria',
                        textAlign: TextAlign.center,
                        style: context.texts.headlineSmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Hay una versión nueva de Kiss Music. '
                        'Actualízala para continuar.',
                        textAlign: TextAlign.center,
                        style: context.texts.bodyMedium,
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _message!,
                          textAlign: TextAlign.center,
                          style: context.texts.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      if (_immediateAllowed)
                        FilledButton(
                          onPressed: _updating ? null : _startImmediateUpdate,
                          child: Text(
                            _updating
                                ? 'Abriendo Google Play...'
                                : 'Actualizar ahora',
                          ),
                        ),
                      TextButton(
                        onPressed: _openPlayStore,
                        child: const Text('Abrir Google Play'),
                      ),
                      TextButton(
                        onPressed: _checking ? null : _checkForUpdate,
                        child: const Text('Comprobar de nuevo'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
