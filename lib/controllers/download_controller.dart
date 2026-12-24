import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_job.dart';
import '../models/youtube_track.dart';
import '../services/panel_download_service.dart';

class DownloadController extends ChangeNotifier {
  DownloadController({required this.onSaved});

  static const _jobsKey = 'kiss_download_jobs_v1';
  static const _urlKey = 'kiss_panel_url_v1';
  static const _defaultUrl = String.fromEnvironment(
    'KISS_PANEL_URL',
    defaultValue: 'https://kiss.77-113-73-21.sslip.io',
  );

  final Future<void> Function() onSaved;
  final List<DownloadJob> _jobs = [];
  final Set<String> _transferring = {};
  final Set<String> _submitting = {};
  PanelDownloadService? _service;
  Timer? _timer;
  Future<void>? _initialization;
  bool _polling = false;
  bool _disposed = false;
  String _baseUrl = _defaultUrl;
  String? connectionError;

  List<DownloadJob> get jobs => List.unmodifiable(_jobs);
  String get baseUrl => _baseUrl;
  bool isSubmitting(String videoId) => _submitting.contains(videoId);
  bool get hasActiveDownloads =>
      _submitting.isNotEmpty ||
      _transferring.isNotEmpty ||
      _jobs.any(
        (job) =>
            !job.isSaved &&
            job.localError == null &&
            (job.isActive || job.status == 'completed'),
      );

  DownloadJob? jobForVideo(String videoId) {
    for (final job in _jobs) {
      if (job.videoId == videoId) return job;
    }
    return null;
  }

  Future<void> init() => _initialization ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_urlKey);
    _baseUrl = savedUrl == null || savedUrl == 'http://10.0.2.2:3001'
        ? _defaultUrl
        : Uri.parse(savedUrl).replace(userInfo: '').toString();
    _service = PanelDownloadService(_baseUrl);
    final saved = prefs.getString(_jobsKey);
    if (saved != null) {
      try {
        final list = jsonDecode(saved) as List<dynamic>;
        _jobs.addAll(
          list.whereType<Map<String, dynamic>>().map(DownloadJob.fromJson),
        );
      } catch (_) {
        // A damaged local history should not prevent downloads.
      }
    }
    if (!_disposed) notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    if (_jobs.isNotEmpty) await _poll();
  }

  Future<void> setBaseUrl(String value) async {
    await init();
    final url = value.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const PanelDownloadException(
        'Escribe una dirección http o https válida.',
      );
    }
    _baseUrl = url;
    _service?.dispose();
    _service = PanelDownloadService(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_urlKey, url);
    connectionError = null;
    notifyListeners();
    await _poll(force: true);
  }

  Future<void> enqueue(YouTubeTrack track) async {
    if (!_submitting.add(track.videoId)) return;
    notifyListeners();
    try {
      await init();
      final existing = jobForVideo(track.videoId);
      if (existing != null) {
        if (existing.isSaved || existing.isActive) return;
        if (existing.status == 'completed') {
          await retryTransfer(existing.id);
        } else {
          final data = await _service!.retry(existing.id);
          _replace(DownloadJob.fromPanel(data, previous: existing));
          await _persist();
        }
        return;
      }
      final data = await _service!.start(track);
      connectionError = null;
      _jobs.insert(0, DownloadJob.fromPanel(data));
      notifyListeners();
      await _persist();
    } finally {
      _submitting.remove(track.videoId);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> retry(String id) async {
    await init();
    final job = _jobs.where((item) => item.id == id).firstOrNull;
    if (job == null) return;
    if (job.status == 'completed') return retryTransfer(id);
    final data = await _service!.retry(id);
    _replace(DownloadJob.fromPanel(data, previous: job));
    await _persist();
  }

  Future<void> retryTransfer(String id) async {
    final job = _jobs.where((item) => item.id == id).firstOrNull;
    if (job == null || job.isSaved) return;
    _replace(job.copyWith(clearLocalError: true));
    await _transfer(job.id);
  }

  Future<void> refresh() async {
    await init();
    await _poll(force: true);
  }

  Future<void> _poll({bool force = false}) async {
    if (_polling ||
        _disposed ||
        _service == null ||
        (!force &&
            !_jobs.any(
              (job) =>
                  !job.isSaved &&
                  (job.isActive ||
                      (job.status == 'completed' && job.localError == null)),
            ))) {
      return;
    }
    _polling = true;
    try {
      final remote = await _service!.list();
      if (_disposed) return;
      connectionError = null;
      final byId = {for (final item in remote) item['id']: item};
      for (var i = 0; i < _jobs.length; i++) {
        final current = _jobs[i];
        final data = byId[current.id];
        if (data is Map<String, dynamic>) {
          _jobs[i] = DownloadJob.fromPanel(data, previous: current);
        }
      }
      notifyListeners();
      await _persist();
      for (final job in List<DownloadJob>.of(_jobs)) {
        if (job.status == 'completed' &&
            !job.isSaved &&
            job.localError == null) {
          unawaited(_transfer(job.id));
        }
      }
    } catch (e) {
      if (_disposed) return;
      connectionError = e.toString();
      notifyListeners();
    } finally {
      _polling = false;
    }
  }

  Future<void> _transfer(String id) async {
    if (!_transferring.add(id) || _disposed) return;
    final job = _jobs.where((item) => item.id == id).firstOrNull;
    if (job == null) {
      _transferring.remove(id);
      if (!_disposed) notifyListeners();
      return;
    }
    _replace(job.copyWith(transferPercent: 0));
    try {
      final uri = await _service!.saveToDevice(id, job.fileName, (progress) {
        final current = _jobs.where((item) => item.id == id).firstOrNull;
        if (current != null && !_disposed) {
          _replace(current.copyWith(transferPercent: progress));
        }
      });
      if (_disposed) return;
      final current = _jobs.where((item) => item.id == id).firstOrNull;
      if (current != null) {
        _replace(
          current.copyWith(
            localUri: uri,
            clearTransferPercent: true,
            clearLocalError: true,
          ),
        );
        await _persist();
        try {
          await onSaved();
        } catch (_) {
          // El audio ya está guardado; una recarga fallida no lo invalida.
        }
      }
    } catch (e) {
      if (_disposed) return;
      final current = _jobs.where((item) => item.id == id).firstOrNull;
      if (current != null) {
        _replace(
          current.copyWith(
            localError: e.toString(),
            clearTransferPercent: true,
          ),
        );
        await _persist();
      }
    } finally {
      _transferring.remove(id);
      if (!_disposed) notifyListeners();
    }
  }

  void _replace(DownloadJob next) {
    final index = _jobs.indexWhere((job) => job.id == next.id);
    if (index == -1 || _disposed) return;
    _jobs[index] = next;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _jobsKey,
      jsonEncode(_jobs.map((job) => job.toJson()).toList()),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _service?.dispose();
    super.dispose();
  }
}
