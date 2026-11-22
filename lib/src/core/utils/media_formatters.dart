/// Shared formatting and classification utilities for media metadata.
enum MediaResolutionTier { uhd4k, fhd1080p, hd720p, sd }

/// Classifies width/height (and optional title keywords) into a standard tier.
MediaResolutionTier? classifyMediaResolution({
  int? width,
  int? height,
  String? titleHint,
}) {
  final w = width ?? 0;
  final h = height ?? 0;
  final title = (titleHint ?? '').toLowerCase();

  if (w >= 3840 ||
      h >= 2160 ||
      title.contains('4k') ||
      title.contains('2160')) {
    return MediaResolutionTier.uhd4k;
  }
  if (w >= 1920 || h >= 1080 || title.contains('1080')) {
    return MediaResolutionTier.fhd1080p;
  }
  if (w >= 1280 || h >= 720 || title.contains('720')) {
    return MediaResolutionTier.hd720p;
  }
  if (w > 0 && h > 0) {
    return MediaResolutionTier.sd;
  }
  return titleHint != null ? MediaResolutionTier.sd : null;
}

/// Formats a byte count using binary IEC thresholds (`1024`).
String formatByteSize(
  int? bytes, {
  String emptyLabel = '0 B',
  int gbDecimals = 2,
  int mbDecimals = 1,
  int kbDecimals = 1,
  bool includeBytesUnit = true,
}) {
  final size = bytes;
  if (size == null || size <= 0) return emptyLabel;
  if (includeBytesUnit && size < 1024) return '$size B';
  if (size < 1024 * 1024) {
    return '${(size / 1024).toStringAsFixed(kbDecimals)} KB';
  }
  if (size < 1024 * 1024 * 1024) {
    return '${(size / (1024 * 1024)).toStringAsFixed(mbDecimals)} MB';
  }
  return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(gbDecimals)} GB';
}
