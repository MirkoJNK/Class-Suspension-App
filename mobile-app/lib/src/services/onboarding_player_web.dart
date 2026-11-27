// The Chrome JS build uses the DOM media API so play() is actually invoked
// within the originating gesture, rather than after plugin setup awaits.
// This implementation is selected only for Dart HTML targets, not native.
// ignore: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

class OnboardingPlayer {
  final html.AudioElement _element = html.AudioElement()..preload = 'auto';
  String? _asset;
  bool _disposed = false;

  void prepare(String asset) {
    if (_disposed || _asset == asset) return;
    _asset = asset;
    // Flutter web copies bundled assets under assets/ (including the asset's
    // original assets/ prefix). Resolve relative to the configured base href.
    _element.src = 'assets/assets/$asset';
    _element.load();
  }

  Future<void> play(String asset, {required double volume}) async {
    if (_disposed) throw StateError('Audio channel disposed');
    prepare(asset);
    _element.volume = volume;
    // No await before calling HTMLMediaElement.play(). Browser permission
    // still depends on its autoplay policy; rejection propagates to fallback.
    await _element.play();
  }

  Future<void> stop() async {
    if (_disposed) return;
    _element.pause();
    try { _element.currentTime = 0; } catch (_) {}
  }

  Future<void> setVolume(double volume) async {
    if (!_disposed) _element.volume = volume;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _element.pause();
    _element.removeAttribute('src');
    _element.load();
  }
}
