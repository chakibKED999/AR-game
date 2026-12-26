import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'models.dart';
import 'ui.dart';

class ArenaHitEvent {
  const ArenaHitEvent({
    required this.type,
    this.target = 'boss',
    this.impId = '',
    this.weapon = 'bow',
    this.weakpoint = false,
  });
  final String type, target, impId, weapon;
  final bool weakpoint;

  factory ArenaHitEvent.fromJson(Json data) => ArenaHitEvent(
    type: data['type'] ?? 'miss_swing',
    target: data['target'] ?? 'boss',
    impId: data['impId'] ?? '',
    weapon: data['weapon'] ?? 'bow',
    weakpoint: data['weakpoint'] == true,
  );
}

class ArArenaStatePayload {
  const ArArenaStatePayload({
    required this.phase,
    required this.bossAction,
    required this.bossX,
    required this.bossZ,
    required this.weakpointOpen,
    required this.shieldUp,
    required this.weapon,
    required this.imps,
    required this.room,
  });
  final int phase;
  final String bossAction, weapon;
  final double bossX, bossZ;
  final bool weakpointOpen, shieldUp;
  final List<ImpEntity> imps;
  final RoomGeometry room;

  Json toJson() => {
    'phase': phase,
    'bossAction': bossAction,
    'bossX': bossX,
    'bossZ': bossZ,
    'weakpointOpen': weakpointOpen,
    'shieldUp': shieldUp,
    'weapon': weapon,
    'imps': [for (final i in imps) i.toJson()],
    'room': room.toJson(),
  };
}

/// Hosts Three.js .glb WebGL AR rendering transparently over live CameraPreview,
/// with a lightweight CustomPainter fallback when running headless widget tests.
class ArArenaView extends StatefulWidget {
  const ArArenaView({
    super.key,
    required this.state,
    required this.onEvent,
  });
  final ArArenaStatePayload state;
  final ValueChanged<ArenaHitEvent> onEvent;

  @override
  State<ArArenaView> createState() => ArArenaViewState();
}

class ArArenaViewState extends State<ArArenaView>
    with SingleTickerProviderStateMixin {
  HttpServer? _assetServer;
  WebViewController? _webController;
  bool _webReady = false;
  bool _useWebGl = false;
  late final AnimationController _fallbackTick = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void initState() {
    super.initState();
    _initRenderer();
  }

  Future<void> _initRenderer() async {
    if (WebViewPlatform.instance == null) {
      return;
    }
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _assetServer = server;
      unawaited(_serveAssets(server));

      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..addJavaScriptChannel(
          'EldenChannel',
          onMessageReceived: (msg) {
            try {
              final data = jsonDecode(msg.message) as Json;
              final ev = ArenaHitEvent.fromJson(data);
              if (ev.type == 'ready') {
                _webReady = true;
                _pushState();
              } else {
                widget.onEvent(ev);
              }
            } catch (_) {}
          },
        )
        ..loadRequest(Uri.parse('http://127.0.0.1:${server.port}/arena.html'));

      if (!mounted) return;
      setState(() {
        _webController = ctrl;
        _useWebGl = true;
      });
    } catch (_) {
      // Fall back to Dart 2.5D painter if local WebView cannot start.
    }
  }

  Future<void> _serveAssets(HttpServer server) async {
    await for (final req in server) {
      final clean = req.uri.path.replaceFirst(RegExp(r'^/+'), '');
      final assetPath = 'assets/ar/${clean.isEmpty ? 'arena.html' : clean}';
      try {
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List();
        final ext = assetPath.split('.').last.toLowerCase();
        req.response.headers.contentType = switch (ext) {
          'html' => ContentType.html,
          'js' => ContentType('application', 'javascript', charset: 'utf-8'),
          'glb' => ContentType('model', 'gltf-binary'),
          _ => ContentType.binary,
        };
        req.response.add(bytes);
      } catch (_) {
        req.response.statusCode = HttpStatus.notFound;
      }
      await req.response.close();
    }
  }

  @override
  void didUpdateWidget(covariant ArArenaView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pushState();
    if (!_useWebGl) _fallbackTick.forward(from: 0);
  }

  void _pushState() {
    if (!_webReady || _webController == null) return;
    final payload = jsonEncode(widget.state.toJson());
    unawaited(_webController!.runJavaScript('window.ArenaBridge?.updateState($payload);'));
  }

  void fireWeapon(String weapon) {
    if (_webReady && _webController != null) {
      unawaited(
        _webController!.runJavaScript(
          'window.ArenaBridge?.fireWeapon(${jsonEncode(weapon)});',
        ),
      );
    } else {
      // Deterministic hit check in headless/fallback mode
      if (widget.state.imps.isNotEmpty) {
        widget.onEvent(
          ArenaHitEvent(
            type: 'hit',
            target: 'imp',
            impId: widget.state.imps.first.id,
            weapon: weapon,
          ),
        );
      } else {
        widget.onEvent(
          ArenaHitEvent(
            type: 'hit',
            target: 'boss',
            weapon: weapon,
            weakpoint: widget.state.weakpointOpen,
          ),
        );
      }
    }
  }

  void triggerDodge() {
    if (_webReady && _webController != null) {
      unawaited(_webController!.runJavaScript('window.ArenaBridge?.triggerDodge();'));
    }
  }

  void triggerAllyBeam() {
    if (_webReady && _webController != null) {
      unawaited(_webController!.runJavaScript('window.ArenaBridge?.triggerAllyBeam();'));
    }
  }

  void calibrate() {
    if (_webReady && _webController != null) {
      unawaited(_webController!.runJavaScript('window.ArenaBridge?.calibrate();'));
    }
  }

  @override
  void dispose() {
    _fallbackTick.dispose();
    unawaited(_assetServer?.close(force: true));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_useWebGl && _webController != null) {
      return IgnorePointer(
        ignoring: false,
        child: WebViewWidget(controller: _webController!),
      );
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _fallbackTick,
        builder: (context, _) => CustomPaint(
          painter: _FallbackArenaPainter(widget.state, _fallbackTick.value),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _FallbackArenaPainter extends CustomPainter {
  const _FallbackArenaPainter(this.state, this.t);
  final ArArenaStatePayload state;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (state.bossAction == 'defeated') return;
    final depthScale = (5.4 / (state.bossZ.abs().clamp(1.7, 5.4))).clamp(0.5, 1.35);
    final cx = size.width * (0.5 + state.bossX * 0.22);
    final cy = size.height * 0.45;
    final bob = math.sin(t * math.pi * 2) * 5;

    // Room doorway silhouette hint
    final dw = state.room.doorwayBox;
    final doorRect = Rect.fromLTRB(
      dw[0] * size.width,
      dw[1] * size.height,
      dw[2] * size.width,
      dw[3] * size.height,
    );
    canvas.drawRect(
      doorRect,
      Paint()
        ..color = obsidian.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Veyr, the Hollow Bell silhouette
    final h = 150 * depthScale;
    final w = 100 * depthScale;
    final bodyPaint = Paint()..color = const Color(0xFF473725).withValues(alpha: .92);
    final bellRect = RRect.fromRectAndCorners(
      Rect.fromCenter(center: Offset(cx, cy - h * 0.34 + bob), width: w * 0.62, height: h * 0.45),
      topLeft: Radius.circular(w * 0.25),
      topRight: Radius.circular(w * 0.25),
    );
    canvas.drawRRect(bellRect, bodyPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + h * 0.1 + bob), width: w, height: h * 0.68),
        const Radius.circular(18),
      ),
      Paint()..color = const Color(0xFF1C1719).withValues(alpha: .94),
    );

    // Solar Eclipse Chest Core
    final coreCenter = Offset(cx, cy + bob);
    canvas.drawCircle(
      coreCenter,
      20 * depthScale,
      Paint()
        ..color = (state.phase >= 3 ? ember : brightGold).withValues(alpha: .55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawCircle(coreCenter, 12 * depthScale, Paint()..color = obsidian);
    canvas.drawCircle(
      coreCenter,
      14 * depthScale,
      Paint()
        ..color = state.weakpointOpen ? brightGold : gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Imp minions
    for (final imp in state.imps) {
      final ix = size.width * (0.5 + imp.x * 0.25);
      final iy = size.height * 0.64;
      canvas.drawCircle(Offset(ix, iy), 16, Paint()..color = const Color(0xFF282022));
      canvas.drawCircle(Offset(ix - 5, iy - 3), 2.5, Paint()..color = ember);
      canvas.drawCircle(Offset(ix + 5, iy - 3), 2.5, Paint()..color = ember);
    }
  }

  @override
  bool shouldRepaint(_FallbackArenaPainter old) =>
      old.state != state || old.t != t;
}
