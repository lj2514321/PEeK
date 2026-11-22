import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

enum PeekMediaImageKind { poster, backdrop, episode, person, library }

abstract final class PeekMediaImageCache {
  static const cacheName = 'peek_media_images_v1';
  static const stalePeriod = Duration(days: 30);
  static const maxObjects = 600;
  static const _secretQueryNames = {
    'api_key',
    'apikey',
    'access_token',
    'token',
  };

  static final BaseCacheManager instance = CacheManager(
    Config(
      cacheName,
      stalePeriod: stalePeriod,
      maxNrOfCacheObjects: maxObjects,
    ),
  );

  static String keyFor(Uri uri) {
    final safeQuery = <String, List<String>>{};
    for (final entry in uri.queryParametersAll.entries) {
      if (!_secretQueryNames.contains(entry.key.toLowerCase())) {
        safeQuery[entry.key] = entry.value;
      }
    }
    return uri
        .replace(userInfo: '', queryParameters: safeQuery)
        .normalizePath()
        .toString();
  }

  static Future<void> clear() => instance.emptyCache();
}

class PeekMediaImage extends StatelessWidget {
  const PeekMediaImage({
    super.key,
    required this.uri,
    this.headers = const {},
    this.kind = PeekMediaImageKind.poster,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.width,
    this.height,
    this.placeholderIconColor = AppColors.textTertiary,
    this.placeholderBackground,
    this.placeholderIconSize,
    this.placeholderIcon,
    this.cacheManager,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fadeInDuration,
    this.fadeOutDuration,
  });

  final Uri? uri;
  final Map<String, String> headers;
  final PeekMediaImageKind kind;
  final BoxFit fit;
  final Alignment alignment;
  final double? width;
  final double? height;
  final Color placeholderIconColor;
  final Color? placeholderBackground;
  final double? placeholderIconSize;
  final IconData? placeholderIcon;
  final BaseCacheManager? cacheManager;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final Duration? fadeInDuration;
  final Duration? fadeOutDuration;

  static ImageProvider provider(
    Uri uri, {
    Map<String, String> headers = const {},
    PeekMediaImageKind kind = PeekMediaImageKind.poster,
    double? width,
    int? memCacheWidth,
    int? memCacheHeight,
    BaseCacheManager? cacheManager,
  }) {
    final targetMemWidth = memCacheWidth ?? _defaultMemCacheWidth(kind, width);
    final targetMemHeight = memCacheHeight;
    if (uri.scheme == 'file') {
      return ResizeImage(
        FileImage(File.fromUri(uri)),
        width: targetMemWidth,
        height: targetMemHeight,
      );
    }
    return ResizeImage.resizeIfNeeded(
      targetMemWidth,
      targetMemHeight,
      CachedNetworkImageProvider(
        uri.toString(),
        headers: headers,
        cacheManager: cacheManager ?? PeekMediaImageCache.instance,
        cacheKey: PeekMediaImageCache.keyFor(uri),
      ),
    );
  }

  static Future<void> precache(
    BuildContext context,
    Uri uri, {
    Map<String, String> headers = const {},
    PeekMediaImageKind kind = PeekMediaImageKind.poster,
    double? width,
    int? memCacheWidth,
    int? memCacheHeight,
    BaseCacheManager? cacheManager,
  }) {
    return precacheImage(
      provider(
        uri,
        headers: headers,
        kind: kind,
        width: width,
        memCacheWidth: memCacheWidth,
        memCacheHeight: memCacheHeight,
        cacheManager: cacheManager,
      ),
      context,
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageUri = uri;
    if (imageUri == null) {
      return _placeholder(loading: false, failed: false);
    }

    final targetMemWidth = memCacheWidth ?? _defaultMemCacheWidth(kind, width);
    final targetMemHeight = memCacheHeight;

    if (imageUri.scheme == 'file') {
      return Image.file(
        File.fromUri(imageUri),
        width: width,
        height: height,
        cacheWidth: targetMemWidth,
        cacheHeight: targetMemHeight,
        fit: fit,
        alignment: alignment,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(loading: false, failed: true),
      );
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return CachedNetworkImage(
      imageUrl: imageUri.toString(),
      httpHeaders: headers,
      cacheManager: cacheManager ?? PeekMediaImageCache.instance,
      cacheKey: PeekMediaImageCache.keyFor(imageUri),
      width: width,
      height: height,
      memCacheWidth: targetMemWidth,
      memCacheHeight: targetMemHeight,
      fit: fit,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
      // Jellyfin/Emby URLs already request an appropriate maxWidth. Supplying
      // disk resize dimensions here would require an ImageCacheManager and
      // makes a plain custom CacheManager fail every image in debug builds.
      useOldImageOnUrlChange: true,
      placeholderFadeInDuration: Duration.zero,
      fadeOutDuration:
          fadeOutDuration ??
          (disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 90)),
      fadeInDuration:
          fadeInDuration ??
          (disableAnimations ? Duration.zero : AppMotion.fast),
      placeholder: (_, _) => _placeholder(loading: true, failed: false),
      errorWidget: (_, _, _) => _placeholder(loading: false, failed: true),
    );
  }

  Widget _placeholder({required bool loading, required bool failed}) {
    final icon = failed
        ? Icons.broken_image_rounded
        : placeholderIcon ?? _iconFor(kind);
    final iconOpacity = loading ? 0.42 : 0.72;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: placeholderBackground ?? AppColors.surfaceLow,
        gradient: placeholderBackground == null
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.surfaceHigh, AppColors.surfaceLow],
              )
            : null,
      ),
      child: Center(
        child: Icon(
          icon,
          size: placeholderIconSize ?? _iconSizeFor(kind),
          color: placeholderIconColor.withValues(alpha: iconOpacity),
        ),
      ),
    );
  }
}

IconData _iconFor(PeekMediaImageKind kind) {
  return switch (kind) {
    PeekMediaImageKind.poster => Icons.movie_rounded,
    PeekMediaImageKind.backdrop => Icons.local_movies_rounded,
    PeekMediaImageKind.episode => Icons.live_tv_rounded,
    PeekMediaImageKind.person => Icons.person_rounded,
    PeekMediaImageKind.library => Icons.video_library_rounded,
  };
}

double _iconSizeFor(PeekMediaImageKind kind) {
  return switch (kind) {
    PeekMediaImageKind.backdrop => 72,
    PeekMediaImageKind.person => 30,
    PeekMediaImageKind.poster ||
    PeekMediaImageKind.episode ||
    PeekMediaImageKind.library => 38,
  };
}

int? _defaultMemCacheWidth(PeekMediaImageKind kind, double? width) {
  if (width != null && width > 0) {
    return (width * 2.2).round().clamp(120, 1920);
  }
  return switch (kind) {
    PeekMediaImageKind.poster => 440,
    PeekMediaImageKind.backdrop => 960,
    PeekMediaImageKind.episode => 600,
    PeekMediaImageKind.person => 280,
    PeekMediaImageKind.library => 400,
  };
}
