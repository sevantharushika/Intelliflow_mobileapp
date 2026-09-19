import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'dashboard_screen.dart';

class StartupVideo extends StatefulWidget {
  const StartupVideo({super.key});

  @override
  State<StartupVideo> createState() => _StartupVideoState();
}

class _StartupVideoState extends State<StartupVideo> {

  late VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.asset(
      'assets/intro.mp4',
    )
      ..initialize().then((_) {
        setState(() {});
        _controller.play();
      });

    _controller.addListener(() {

      if (_controller.value.isInitialized &&
          _controller.value.position >= _controller.value.duration) {

        // Replace this with your actual home page
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
           builder: (context) => const DashboardScreen(),
          ),
        );
      }

    });
  }


  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: Colors.white,

      body: Center(

        child: _controller.value.isInitialized

            ? AspectRatio(
                aspectRatio: _controller.value.aspectRatio,
                child: VideoPlayer(_controller),
              )

            : const CircularProgressIndicator(),

      ),
    );
  }
}