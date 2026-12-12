class DownloadJob {
  const DownloadJob({
    required this.id,
    required this.videoId,
    required this.title,
    required this.artist,
    required this.thumbnailUrl,
    required this.status,
    required this.percent,
    this.fileName,
    this.error,
    this.localError,
    this.localUri,
    this.transferPercent,
  });

  final String id;
  final String videoId;
  final String title;
  final String artist;
  final String thumbnailUrl;
  final String status;
  final double percent;
  final String? fileName;
  final String? error;
  final String? localError;
  final String? localUri;
  final double? transferPercent;

  bool get isSaved => localUri != null;
  bool get isActive => const {
    'queued',
    'preparing',
    'downloading',
    'processing',
  }.contains(status);

  DownloadJob copyWith({
    String? status,
    double? percent,
    String? fileName,
    String? error,
    String? localError,
    String? localUri,
    double? transferPercent,
    bool clearTransferPercent = false,
    bool clearLocalError = false,
  }) => DownloadJob(
    id: id,
    videoId: videoId,
    title: title,
    artist: artist,
    thumbnailUrl: thumbnailUrl,
    status: status ?? this.status,
    percent: percent ?? this.percent,
    fileName: fileName ?? this.fileName,
    error: error ?? this.error,
    localError: clearLocalError ? null : localError ?? this.localError,
    localUri: localUri ?? this.localUri,
    transferPercent: clearTransferPercent
        ? null
        : transferPercent ?? this.transferPercent,
  );

  factory DownloadJob.fromPanel(
    Map<String, dynamic> data, {
    DownloadJob? previous,
  }) => DownloadJob(
    id: data['id'] as String? ?? previous?.id ?? '',
    videoId: data['videoId'] as String? ?? previous?.videoId ?? '',
    title: data['title'] as String? ?? previous?.title ?? 'Canción',
    artist: data['uploader'] as String? ?? previous?.artist ?? '',
    thumbnailUrl: data['thumbnail'] as String? ?? previous?.thumbnailUrl ?? '',
    status: data['status'] as String? ?? previous?.status ?? 'queued',
    percent: (data['percent'] as num?)?.toDouble() ?? previous?.percent ?? 0,
    fileName: data['fileName'] as String? ?? previous?.fileName,
    error: data.containsKey('error')
        ? data['error'] as String?
        : previous?.error,
    localError: previous?.localError,
    localUri: previous?.localUri,
    transferPercent: previous?.transferPercent,
  );

  factory DownloadJob.fromJson(Map<String, dynamic> data) => DownloadJob(
    id: data['id'] as String? ?? '',
    videoId: data['videoId'] as String? ?? '',
    title: data['title'] as String? ?? 'Canción',
    artist: data['artist'] as String? ?? '',
    thumbnailUrl: data['thumbnailUrl'] as String? ?? '',
    status: data['status'] as String? ?? 'queued',
    percent: (data['percent'] as num?)?.toDouble() ?? 0,
    fileName: data['fileName'] as String?,
    error: data['error'] as String?,
    localError: data['localError'] as String?,
    localUri: data['localUri'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'videoId': videoId,
    'title': title,
    'artist': artist,
    'thumbnailUrl': thumbnailUrl,
    'status': status,
    'percent': percent,
    'fileName': fileName,
    'error': error,
    'localError': localError,
    'localUri': localUri,
  };
}
