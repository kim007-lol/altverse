import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:screenshot/screenshot.dart';

import 'classic_panel_tokens.dart';

class ClassicCapturedSlideBytes {
  const ClassicCapturedSlideBytes({
    required this.bytes,
    required this.mimeType,
    required this.width,
    required this.height,
  });

  final List<int> bytes;
  final String mimeType;
  final int width;
  final int height;
}

/// Limits concurrent slide renders so low-end mobile GPUs avoid memory pressure.
class ClassicCaptureQueue {
  ClassicCaptureQueue({this.maxConcurrent = 2});

  final int maxConcurrent;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() task) async {
    if (_active >= maxConcurrent) {
      final gate = Completer<void>();
      _waiters.addLast(gate);
      await gate.future;
    }
    _active++;
    try {
      return await task();
    } finally {
      _active--;
      if (_waiters.isNotEmpty) {
        _waiters.removeFirst().complete();
      }
    }
  }
}

class ClassicCaptureEngine {
  ClassicCaptureEngine({ClassicCaptureQueue? queue})
      : _queue = queue ?? ClassicCaptureQueue(maxConcurrent: 2);

  final ClassicCaptureQueue _queue;
  final ScreenshotController _screenshot = ScreenshotController();

  /// Captures a live RepaintBoundary at exact 2x ratio and ALWAYS disposes ui.Image.
  Future<ClassicCapturedSlideBytes> captureBoundary(
    GlobalKey boundaryKey, {
    String aspectRatio = '4:5',
  }) {
    return _queue.run(() async {
      final renderObject = boundaryKey.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        throw StateError('RepaintBoundary tidak ditemukan untuk render slide.');
      }
      final ui.Image image = await renderObject.toImage(
        pixelRatio: ClassicPanelTokens.pixelRatio,
      );
      try {
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData == null) {
          throw StateError('Gagal mengekstrak piksel PNG dari slide.');
        }
        return _compressPngToSlideBudget(
          byteData.buffer.asUint8List(),
          aspectRatio: aspectRatio,
        );
      } finally {
        image.dispose();
      }
    });
  }

  /// Captures an offscreen Flutter widget at exact 540xH * 2.0 (1080px width).
  Future<ClassicCapturedSlideBytes> captureOffscreenWidget(
    Widget slideWidget, {
    required BuildContext context,
    String aspectRatio = '4:5',
    Duration delay = const Duration(milliseconds: 30),
  }) {
    return _queue.run(() async {
      final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
      final wrapped = MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: spec.logicalWidth.toDouble(),
            height: spec.logicalHeight.toDouble(),
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontFamily: ClassicPanelTokens.fontFamily),
              child: slideWidget,
            ),
          ),
        ),
      );

      final pngBytes = await _screenshot.captureFromWidget(
        wrapped,
        context: context,
        pixelRatio: ClassicPanelTokens.pixelRatio,
        delay: delay,
        targetSize: Size(
          spec.logicalWidth.toDouble(),
          spec.logicalHeight.toDouble(),
        ),
      );
      return _compressPngToSlideBudget(pngBytes, aspectRatio: aspectRatio);
    });
  }

  /// Compresses raw PNG bytes to stay under target budget (<= 350 KB) with 2 MB hard cap.
  static ClassicCapturedSlideBytes _compressPngToSlideBudget(
    List<int> pngBytes, {
    required String aspectRatio,
  }) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    final decoded = img.decodePng(
      pngBytes is Uint8List ? pngBytes : Uint8List.fromList(pngBytes),
    );
    if (decoded == null) {
      return ClassicCapturedSlideBytes(
        bytes: pngBytes,
        mimeType: 'image/png',
        width: spec.width,
        height: spec.height,
      );
    }

    final resized = (decoded.width != spec.width || decoded.height != spec.height)
        ? img.copyResize(decoded, width: spec.width, height: spec.height)
        : decoded;

    for (final quality in const [86, 78, 70, 62]) {
      final encoded = img.encodeJpg(resized, quality: quality);
      if (encoded.length <= ClassicPanelTokens.targetSlideBytes) {
        return ClassicCapturedSlideBytes(
          bytes: encoded,
          mimeType: 'image/jpeg',
          width: spec.width,
          height: spec.height,
        );
      }
      if (quality == 62 && encoded.length <= ClassicPanelTokens.maxSlideBytes) {
        return ClassicCapturedSlideBytes(
          bytes: encoded,
          mimeType: 'image/jpeg',
          width: spec.width,
          height: spec.height,
        );
      }
    }

    return ClassicCapturedSlideBytes(
      bytes: pngBytes,
      mimeType: 'image/png',
      width: spec.width,
      height: spec.height,
    );
  }
}
