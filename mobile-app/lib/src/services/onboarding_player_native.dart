import 'package:audioplayers/audioplayers.dart';

/// Native playback uses the original plugin. Serialize commands on each
/// channel: a pending old play can never stop a newer playback after it starts.
class OnboardingPlayer {
  final AudioPlayer _player = AudioPlayer();
  Future<void> _tail = Future<void>.value();
  int _epoch = 0;
  bool _disposed = false;

  void prepare(String asset) {} // Native playback uses bundled AssetSource.

  Future<void> _enqueue(Future<void> Function() action) {
    final operation = _tail.then((_) => action());
    _tail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> play(String asset, {required double volume}) {
    if (_disposed) return Future<void>.value();
    final request = ++_epoch;
    return _enqueue(() async {
      if (_disposed || request != _epoch) return;
      await _player.play(AssetSource(asset), volume: volume);
      if (_disposed || request != _epoch) await _player.stop();
    });
  }

  Future<void> stop() {
    ++_epoch;
    if (_disposed) return Future<void>.value();
    return _enqueue(_player.stop);
  }

  Future<void> setVolume(double volume) => _disposed
      ? Future<void>.value() : _enqueue(() => _player.setVolume(volume));

  Future<void> dispose() {
    if (_disposed) return Future<void>.value();
    _disposed = true;
    ++_epoch;
    return _enqueue(_player.dispose);
  }
}
