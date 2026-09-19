import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'dashboard_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  VideoPlayerController? _videoController;

  Timer? _safetyTimer;
  Timer? _fallbackNavigationTimer;

  bool _videoReady = false;
  bool _videoFailed = false;
  bool _navigationStarted = false;

  @override
  void initState() {
    super.initState();

    _initializeVideo();

    // Prevents the splash screen from remaining open
    // if video playback fails to report completion.
    _safetyTimer = Timer(
      const Duration(seconds: 12),
      _openDashboard,
    );
  }

  Future<void> _initializeVideo() async {
    try {
      final VideoPlayerController controller =
          VideoPlayerController.asset(
        'assets/videos/intro.mp4',
      );

      _videoController = controller;

      await controller.initialize();

      if (!mounted) {
        return;
      }

      await controller.setLooping(false);
      await controller.setVolume(0);

      controller.addListener(_checkVideoCompletion);

      setState(() {
        _videoReady = true;
      });

      await controller.play();
    } catch (error) {
      debugPrint(
        'Splash video error: $error',
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _videoFailed = true;
      });

      // Display the fallback image briefly.
      _fallbackNavigationTimer = Timer(
        const Duration(seconds: 2),
        _openDashboard,
      );
    }
  }

  void _checkVideoCompletion() {
    final VideoPlayerController? controller =
        _videoController;

    if (controller == null ||
        !controller.value.isInitialized) {
      return;
    }

    final Duration videoDuration =
        controller.value.duration;

    final Duration currentPosition =
        controller.value.position;

    if (videoDuration == Duration.zero) {
      return;
    }

    if (currentPosition >=
        videoDuration -
            const Duration(milliseconds: 150)) {
      _openDashboard();
    }
  }

  void _openDashboard() {
    if (!mounted || _navigationStarted) {
      return;
    }

    _navigationStarted = true;

    _safetyTimer?.cancel();
    _fallbackNavigationTimer?.cancel();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration:
            const Duration(milliseconds: 450),
        pageBuilder: (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          return const DashboardScreen();
        },
        transitionsBuilder: (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _fallbackNavigationTimer?.cancel();

    final VideoPlayerController? controller =
        _videoController;

    if (controller != null) {
      controller.removeListener(
        _checkVideoCompletion,
      );

      controller.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffDCE5EE),
      body: SizedBox.expand(
        child: _buildSplashContent(),
      ),
    );
  }

  Widget _buildSplashContent() {
    if (_videoFailed) {
      return _buildFallbackImage();
    }

    final VideoPlayerController? controller =
        _videoController;

    if (!_videoReady ||
        controller == null ||
        !controller.value.isInitialized) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _buildFallbackImage(),
          Container(
            color: Colors.white.withOpacity(0.12),
          ),
          const Center(
            child: SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Color(0xff143A70),
              ),
            ),
          ),
        ],
      );
    }

    final Size videoSize =
        controller.value.size;

    return FittedBox(
      fit: BoxFit.cover,
      alignment: Alignment.center,
      child: SizedBox(
        width: videoSize.width,
        height: videoSize.height,
        child: VideoPlayer(controller),
      ),
    );
  }

  Widget _buildFallbackImage() {
    return Image.asset(
      'assets/images/splash_fallback.jpg',
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      errorBuilder: (
        BuildContext context,
        Object error,
        StackTrace? stackTrace,
      ) {
        return const ColoredBox(
          color: Color(0xffDCE5EE),
          child: Center(
            child: Text(
              'Intelliflow',
              style: TextStyle(
                color: Color(0xff143A70),
                fontSize: 38,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      },
    );
  }
}