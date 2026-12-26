import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ui.dart';

class CameraPanel extends StatefulWidget {
  const CameraPanel({
    super.key,
    required this.onPhoto,
    this.arBackdrop = false,
  });
  final ValueChanged<Uint8List> onPhoto;
  final bool arBackdrop;
  @override
  State<CameraPanel> createState() => CameraPanelState();
}

class CameraPanelState extends State<CameraPanel> with WidgetsBindingObserver {
  CameraController? controller;
  String? problem;
  bool blocked = false, taking = false;
  bool wasPaused = false;
  int generation = 0;
  Future<void> queue = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reopen();
  }

  void reopen() {
    final version = ++generation;
    queue = queue.then((_) async {
      if (!mounted || version != generation) return;
      final previous = controller;
      setState(() {
        controller = null;
        problem = null;
        blocked = false;
      });
      CameraController? next;
      try {
        await previous?.dispose();
        var permission = await Permission.camera.status;
        if (!permission.isGranted && !permission.isPermanentlyDenied) {
          permission = await Permission.camera.request();
        }
        if (!mounted || version != generation) return;
        if (!permission.isGranted) {
          setState(() {
            blocked = permission.isPermanentlyDenied;
            problem =
                'Camera permission is required to scan your room and project AR monsters.';
          });
          return;
        }
        final cameras = await availableCameras();
        if (cameras.isEmpty) throw CameraException('empty', 'No camera');
        final back = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        );
        next = CameraController(
          back,
          ResolutionPreset.high,
          enableAudio: false,
        );
        await next.initialize();
        if (!mounted || version != generation) return;
        setState(() => controller = next);
        next = null;
      } catch (_) {
        if (mounted && version == generation) {
          setState(
            () => problem =
                'Camera unavailable. Close other camera apps or retry.',
          );
        }
      } finally {
        await next?.dispose();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (wasPaused) {
        wasPaused = false;
        reopen();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      wasPaused = true;
      release();
    }
  }

  void release() {
    generation++;
    final old = controller;
    controller = null;
    queue = queue.then((_) => old?.dispose());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    release();
    super.dispose();
  }

  Future<bool> capture() async {
    final cam = controller;
    if (taking || cam == null || !cam.value.isInitialized) return false;
    setState(() => taking = true);
    try {
      final image = await cam.takePicture();
      try {
        final bytes = await image.readAsBytes();
        if (mounted && cam == controller) {
          widget.onPhoto(bytes);
          return true;
        }
        return false;
      } finally {
        try {
          final cache = await getTemporaryDirectory();
          if (path.isWithin(cache.path, image.path)) {
            await File(image.path).delete();
          }
        } on FileSystemException {
          debugPrint('Photo cache cleanup skipped.');
        }
      }
    } catch (_) {
      if (mounted) {
        message(context, 'Capture failed. Try again in a moment.');
      }
      return false;
    } finally {
      if (mounted) setState(() => taking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cam = controller;
    if (problem != null) {
      if (widget.arBackdrop) {
        return ColoredBox(
          color: obsidian,
          child: Center(
            child: Problem(
              problem!,
              blocked ? openAppSettings : reopen,
              action: blocked ? 'Android Settings' : 'Retry',
              icon: Icons.no_photography_outlined,
            ),
          ),
        );
      }
      return Problem(
        problem!,
        blocked ? openAppSettings : reopen,
        action: blocked ? 'Android Settings' : 'Retry',
        icon: Icons.no_photography_outlined,
      );
    }
    if (cam == null || !cam.value.isInitialized) {
      return widget.arBackdrop
          ? const ColoredBox(color: obsidian, child: Waiting())
          : const Waiting();
    }
    if (widget.arBackdrop) {
      return ColoredBox(
        color: Colors.black,
        child: SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: cam.value.previewSize?.height ?? 720,
              height: cam.value.previewSize?.width ?? 1280,
              child: CameraPreview(cam),
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(child: CameraPreview(cam)),
                  const IgnorePointer(child: CustomPaint(painter: _Corners())),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          button: true,
          label: 'Capture Room Scan',
          child: GestureDetector(
            onTap: capture,
            child: Container(
              width: 74,
              height: 74,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: brightGold, width: 2.5),
              ),
              child: CircleAvatar(
                backgroundColor: gold,
                child: taking
                    ? const CircularProgressIndicator(color: obsidian)
                    : const Icon(
                        Icons.camera_alt_rounded,
                        color: obsidian,
                        size: 28,
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _Corners extends CustomPainter {
  const _Corners();
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()
      ..color = gold.withValues(alpha: .85)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final x in [-1.0, 1.0]) {
      for (final y in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(
          x < 0 ? size.width - 24 : 24,
          y < 0 ? size.height - 24 : 24,
        );
        canvas.scale(x, y);
        canvas.drawPath(
          Path()
            ..moveTo(0, 24)
            ..lineTo(0, 10)
            ..quadraticBezierTo(0, 0, 10, 0)
            ..lineTo(24, 0),
          brush,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Corners oldDelegate) => false;
}
