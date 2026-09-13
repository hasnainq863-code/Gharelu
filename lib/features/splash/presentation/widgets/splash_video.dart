import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class SplashVideo extends StatefulWidget {
  const SplashVideo({
    super.key,
    required this.onStarted,
    required this.onFinished,
  });

  final VoidCallback onStarted;
  final VoidCallback onFinished;

  @override
  State<SplashVideo> createState() => _SplashVideoState();
}

class _SplashVideoState extends State<SplashVideo> {
  late final VideoPlayerController _videoController;

  bool _initialized = false;
  bool _finished = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();

    // Create controller immediately.
    _videoController = VideoPlayerController.asset(
      'assets/videos/servly_splash.mp4',
    );

    // Start initialization immediately.
    _startVideo();
  }

  Future<void> _startVideo() async {
    try {
      // Biggest unavoidable delay is here:
      // Android prepares the video decoder.
      await _videoController.initialize();

      if (!mounted) {
        return;
      }

      // Show VideoPlayer immediately after decoder is ready.
      setState(() {
        _initialized = true;
      });

      _videoController.addListener(_videoListener);

      // No seekTo() - video already starts at zero.
      // No unnecessary operation before play().
      await _videoController.play();

      if (!mounted) {
        return;
      }

      if (!_started) {
        _started = true;
        widget.onStarted();
      }
    } catch (_) {
      _finishSplash();
    }
  }

  void _videoListener() {
    if (_finished || !_videoController.value.isInitialized) {
      return;
    }

    final position = _videoController.value.position;
    final duration = _videoController.value.duration;

    if (duration > Duration.zero &&
        position >= duration - const Duration(milliseconds: 60)) {
      _finishSplash();
    }
  }

  void _finishSplash() {
    if (_finished) {
      return;
    }

    _finished = true;
    widget.onFinished();
  }

  @override
  void dispose() {
    _videoController.removeListener(_videoListener);
    _videoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const ColoredBox(color: Color(0xFF073E47));
    }

    final size = _videoController.value.size;

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(_videoController),
        ),
      ),
    );
  }
}
