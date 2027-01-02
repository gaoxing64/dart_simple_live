import 'dart:io';
import 'dart:math' as math;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';

class NetImage extends StatefulWidget {
  static bool telemetryEnabled = false;

  final String picUrl;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final double borderRadius;
  const NetImage(
    this.picUrl, {
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    super.key,
  });

  @override
  State<NetImage> createState() => _NetImageState();
}

class _NetImageState extends State<NetImage> with SingleTickerProviderStateMixin {
  Stopwatch? _stopwatch;
  bool _logged = false;
  late final AnimationController _fadeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  @override
  void initState() {
    super.initState();
    _restartTelemetry();
  }

  @override
  void didUpdateWidget(covariant NetImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.picUrl != widget.picUrl) {
      _restartTelemetry();
      _fadeController.reset();
    }
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  void _restartTelemetry() {
    _logged = false;
    _stopwatch = NetImage.telemetryEnabled ? (Stopwatch()..start()) : null;
  }

  void _logOnce(String url) {
    final stopwatch = _stopwatch;
    if (_logged || stopwatch == null) {
      return;
    }
    _logged = true;
    stopwatch.stop();
    final message = '[image] ${stopwatch.elapsedMilliseconds}ms '
        '${_sizeLabel(widget.width)}x${_sizeLabel(widget.height)} $url';
    WidgetsBinding.instance.addPostFrameCallback((_) => Log.d(message));
  }

  static String _sizeLabel(double? value) {
    if (value == null) {
      return '?';
    }
    return value.isFinite ? value.toInt().toString() : '∞';
  }

  static double _resolveCacheDpr(BuildContext context) {
    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      final dispatcher = WidgetsBinding.instance.platformDispatcher;
      var maxDpr = 0.0;
      for (final display in dispatcher.displays) {
        final dpr = display.devicePixelRatio;
        if (dpr.isFinite && dpr > maxDpr) {
          maxDpr = dpr;
        }
      }
      for (final view in dispatcher.views) {
        final dpr = view.devicePixelRatio;
        if (dpr.isFinite && dpr > maxDpr) {
          maxDpr = dpr;
        }
      }
      if (maxDpr > 0) {
        return math.min(math.max(maxDpr, 1.0), 3.0);
      }
      return 1.0;
    }
    return MediaQuery.devicePixelRatioOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final placeholderColor = scheme.surfaceContainerHighest;

    if (widget.picUrl.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: Image.asset(
          'assets/images/logo.png',
          width: widget.width,
          height: widget.height,
        ),
      );
    }
    var pic = widget.picUrl;
    if (pic.startsWith('//')) {
      pic = 'https:$pic';
    }

    int? cacheWidth;
    if (widget.width != null && widget.width!.isFinite && widget.width! > 0) {
      final dpr = _resolveCacheDpr(context);
      cacheWidth = (widget.width! * dpr).round().clamp(1, 2048);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: ExtendedImage.network(
        pic,
        fit: widget.fit,
        height: widget.height,
        width: widget.width,
        cacheWidth: cacheWidth,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        loadStateChanged: (state) {
          switch (state.extendedImageLoadState) {
            case LoadState.loading:
              return Container(
                width: widget.width,
                height: widget.height,
                color: placeholderColor,
              );
            case LoadState.completed:
              _logOnce(pic);
              if (state.wasSynchronouslyLoaded || MediaQuery.disableAnimationsOf(context)) {
                return null;
              }
              if (_fadeController.status == AnimationStatus.dismissed) {
                _fadeController.forward();
              }
              return FadeTransition(
                opacity: CurvedAnimation(
                  parent: _fadeController,
                  curve: Curves.easeOut,
                ),
                child: ExtendedRawImage(
                  image: state.extendedImageInfo?.image,
                  width: widget.width,
                  height: widget.height,
                  fit: widget.fit,
                ),
              );
            case LoadState.failed:
              return Container(
                width: widget.width,
                height: widget.height,
                color: placeholderColor,
                alignment: Alignment.center,
                child: Icon(
                  AppIcons.brokenImage,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                  size: 20,
                ),
              );
          }
        },
      ),
    );
  }
}
