import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/download_controller.dart';
import '../models/download_job.dart';
import '../theme/app_theme.dart';
import '../widgets/app_empty_state.dart';

class DownloadsView extends StatelessWidget {
  const DownloadsView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DownloadController>();
    final jobs = controller.jobs;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Descargas'),
        actions: [
          IconButton(
            tooltip: 'Conexión con el panel',
            icon: const Icon(Icons.settings_ethernet_rounded),
            onPressed: () => _showPanelSettings(context, controller),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: controller.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            if (controller.connectionError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                child: _ConnectionNotice(
                  onSettings: () => _showPanelSettings(context, controller),
                ),
              ),
            if (jobs.isEmpty)
              SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.65,
                child: const AppEmptyState(
                  icon: Icons.download_rounded,
                  title: 'Todavía no hay descargas',
                  message:
                      'Busca una canción en Internet y toca el botón de descarga.',
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.sm,
                  bottom: AppSpacing.md,
                ),
                child: Text(
                  '${jobs.length} ${jobs.length == 1 ? 'canción' : 'canciones'}',
                  style: context.texts.bodySmall?.copyWith(
                    color: context.colors.textTertiary,
                  ),
                ),
              ),
              for (final job in jobs) _DownloadTile(job: job),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showPanelSettings(
    BuildContext context,
    DownloadController controller,
  ) async {
    final field = TextEditingController(text: controller.baseUrl);
    final messenger = ScaffoldMessenger.of(context);
    final entered = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Conexión con el panel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Usa la dirección del equipo donde corre KissMusic. '
              'Usa la dirección HTTPS de tu panel: https://kiss.77-113-73-21.sslip.io',
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: field,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Dirección del panel',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, field.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    field.dispose();
    if (entered == null) return;
    try {
      await controller.setBaseUrl(entered);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Uups a Ocurrido un error')),
      );
    }
  }
}

class _ConnectionNotice extends StatelessWidget {
  const _ConnectionNotice({required this.onSettings});
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    child: Row(
      children: [
        Icon(Icons.wifi_off_rounded, color: context.colors.textSecondary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text('Uups a Ocurrido un error', style: context.texts.bodySmall),
        ),
        TextButton(onPressed: onSettings, child: const Text('Configurar')),
      ],
    ),
  );
}

class _DownloadTile extends StatelessWidget {
  const _DownloadTile({required this.job});
  final DownloadJob job;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final controller = context.read<DownloadController>();
    final status = _statusText(job);
    final showProgress =
        !job.isSaved && (job.isActive || job.transferPercent != null);
    final progress = job.transferPercent ?? job.percent / 100;
    final canRetry =
        !job.isSaved &&
        (job.localError != null ||
            const {'error', 'cancelled', 'interrupted'}.contains(job.status));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: job.thumbnailUrl.isEmpty
                ? _placeholder(context)
                : Image.network(
                    job.thumbnailUrl,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _placeholder(context),
                  ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleSmall,
                ),
                if (job.artist.isNotEmpty)
                  Text(
                    job.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall?.copyWith(
                    color: job.isSaved ? colors.primary : colors.textSecondary,
                  ),
                ),
                if (showProgress) ...[
                  const SizedBox(height: AppSpacing.sm),
                  LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 3,
                    backgroundColor: colors.border,
                  ),
                ],
              ],
            ),
          ),
          if (job.isSaved)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Icon(Icons.check_circle_rounded, color: colors.primary),
            )
          else if (canRetry)
            IconButton(
              tooltip: 'Reintentar',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () async {
                try {
                  await controller.retry(job.id);
                } catch (_) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(
                    const SnackBar(content: Text('Uups a Ocurrido un error')),
                  );
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _placeholder(BuildContext context) => Container(
    width: 52,
    height: 52,
    color: context.colors.surface2,
    child: Icon(Icons.music_note_rounded, color: context.colors.textTertiary),
  );

  String _statusText(DownloadJob job) {
    if (job.isSaved) return 'Descargada';
    if (job.localError != null) return 'Uups a Ocurrido un error';
    if (job.transferPercent != null) {
      return 'Finalizando descarga · ${(job.transferPercent! * 100).round()} %';
    }
    return switch (job.status) {
      'queued' => 'En cola',
      'preparing' => 'Preparando descarga',
      'downloading' => 'Descargando · ${job.percent.round()} %',
      'processing' => 'Preparando audio · ${job.percent.round()} %',
      'completed' => 'Finalizando descarga',
      'error' ||
      'cancelled' ||
      'interrupted' => 'Uups a Ocurrido un error',
      _ => job.status,
    };
  }
}
