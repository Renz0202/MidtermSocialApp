import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

class MediaHelper {
  static const String _defaultMimeType = 'image/jpeg';

  static bool isDataUri(String? source) =>
      source != null && source.startsWith('data:');

  static bool isRemoteUrl(String? source) {
    if (source == null || source.isEmpty) {
      return false;
    }

    final uri = Uri.tryParse(source);
    if (uri == null) {
      return false;
    }

    return uri.scheme == 'http' ||
        uri.scheme == 'https' ||
        uri.scheme == 'blob';
  }

  static ImageProvider<Object>? imageProvider(String? source) {
    if (source == null || source.isEmpty) {
      return null;
    }

    if (isDataUri(source)) {
      final bytes = decodeDataUri(source);
      if (bytes == null) {
        return null;
      }
      return MemoryImage(bytes);
    }

    if (isRemoteUrl(source)) {
      return NetworkImage(source);
    }

    return null;
  }

  static Uint8List? decodeDataUri(String source) {
    final parts = source.split(',');
    if (parts.length != 2) {
      return null;
    }

    try {
      return base64Decode(parts.last);
    } catch (_) {
      return null;
    }
  }

  static String buildDataUri(
    Uint8List bytes, {
    String mimeType = _defaultMimeType,
  }) {
    return 'data:$mimeType;base64,${base64Encode(bytes)}';
  }

  static String guessMimeType(String? path) {
    final normalized = path?.toLowerCase() ?? '';

    if (normalized.endsWith('.png')) {
      return 'image/png';
    }
    if (normalized.endsWith('.gif')) {
      return 'image/gif';
    }
    if (normalized.endsWith('.webp')) {
      return 'image/webp';
    }

    return _defaultMimeType;
  }

  static Widget buildImage(
    String source, {
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
    Widget? errorWidget,
  }) {
    final imageProviderValue = imageProvider(source);
    if (imageProviderValue == null) {
      return errorWidget ??
          Container(
            width: width,
            height: height,
            color: Colors.grey.shade300,
            child: const Icon(Icons.image_not_supported),
          );
    }

    return Image(
      image: imageProviderValue,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) {
        return errorWidget ??
            Container(
              width: width,
              height: height,
              color: Colors.grey.shade300,
              child: const Icon(Icons.broken_image),
            );
      },
    );
  }
}
