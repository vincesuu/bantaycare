import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Explicit override for embedders/tests, plus Flutter's accessibility signals.
class CareTransparency extends InheritedWidget {
  const CareTransparency({
    super.key,
    required this.reduceTransparency,
    required super.child,
  });
  final bool reduceTransparency;

  static bool opaqueOf(BuildContext context) =>
      (context
              .dependOnInheritedWidgetOfExactType<CareTransparency>()
              ?.reduceTransparency ??
          false) ||
      MediaQuery.highContrastOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  @override
  bool updateShouldNotify(CareTransparency oldWidget) =>
      reduceTransparency != oldWidget.reduceTransparency;
}

/// iOS Reduce Transparency is not exposed by this Flutter SDK's MediaQuery.
/// The channel reads the native setting and pushes changes; on errors stay opaque.
class CareTransparencyObserver extends StatefulWidget {
  const CareTransparencyObserver({super.key, required this.child});
  final Widget child;
  @override
  State<CareTransparencyObserver> createState() =>
      _CareTransparencyObserverState();
}

class _CareTransparencyObserverState extends State<CareTransparencyObserver>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('bantaycare/appearance');
  bool get _native => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  late bool _reduced;
  int _revision = 0;
  @override
  void initState() {
    super.initState();
    _reduced = _native;
    WidgetsBinding.instance.addObserver(this);
    if (_native) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'reduceTransparencyChanged' &&
            call.arguments is bool) {
          _revision++;
          if (mounted) setState(() => _reduced = call.arguments as bool);
        }
      });
      unawaited(_read());
    }
  }

  Future<void> _read() async {
    final revision = ++_revision;
    try {
      final reduced = await _channel.invokeMethod<bool>('reduceTransparency');
      if (mounted && revision == _revision) {
        setState(() => _reduced = reduced ?? true);
      }
    } on MissingPluginException {
      // Older native binaries keep a readable opaque fallback.
      _fallback(revision);
    } on PlatformException {
      // Do not guess that transparency is permitted when the setting is unknown.
      _fallback(revision);
    }
  }

  void _fallback(int revision) {
    if (mounted && revision == _revision) setState(() => _reduced = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_native && state == AppLifecycleState.resumed) unawaited(_read());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_native) _channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CareTransparency(reduceTransparency: _reduced, child: widget.child);
}
