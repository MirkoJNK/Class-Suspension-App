import 'dart:async';
import 'onboarding_player_native.dart'
    if (dart.library.html) 'onboarding_player_web.dart';

/// Original local SFX, deliberately quieter than owner-supplied narration.
enum SoftCloudCue {
  introPopLeft,
  introPopRight,
  introReveal,
}

/// Playback-optimized copies of the owner-supplied ElevenLabs recordings.
/// Original MP3s remain untouched in assets/audio. No cloud synthesis requests.
class OnboardingAudio {
  OnboardingAudio({bool initiallyMuted = false}) : _muted = initiallyMuted;
  OnboardingPlayer? _voicePlayer;
  OnboardingPlayer? _effectPlayer;
  OnboardingPlayer get _voice => _voicePlayer ??= OnboardingPlayer();
  OnboardingPlayer get _effect => _effectPlayer ??= OnboardingPlayer();
  bool _muted;
  bool _closed = false;
  bool _endingForHome = false;

  /// Observable for lifecycle regression tests; a Home flight must be silent.
  bool get endedForHome => _endingForHome;
  int _generation = 0;
  int _effectGeneration = 0;
  Future<void>? _shutdownFuture;

  bool get muted => _muted;
  static const clips = <String, String>{
    'welcome': 'voice_playback/01_welcome.mp3',
    'school': 'voice_playback/02_school.mp3',
    'campus': 'voice_playback/03_campus.mp3',
    'education': 'voice_playback/04_education.mp3',
    'notifications': 'voice_playback/05_notifications.mp3',
    'completion': 'voice_playback/06_completion.mp3',
  };

  static const cueAssets = <SoftCloudCue, String>{
    SoftCloudCue.introPopLeft: 'sfx/onboarding/intro_pop_left.wav',
    SoftCloudCue.introPopRight: 'sfx/onboarding/intro_pop_right.wav',
    SoftCloudCue.introReveal: 'sfx/onboarding/intro_reveal_pwoof.wav',
  };

  static const cueVolume = <SoftCloudCue, double>{
    SoftCloudCue.introPopLeft: .27,
    SoftCloudCue.introPopRight: .25,
    SoftCloudCue.introReveal: .24,
  };

  /// Preload the two first assets without emitting sound. Failure is harmless.
  void prepareGreeting() {
    if (_closed || _endingForHome || _muted) return;
    try {
      _effect.prepare(cueAssets[SoftCloudCue.introPopLeft]!);
      _voice.prepare(clips['welcome']!);
    } catch (_) {}
  }

  /// The Welcome narration runs after the visual intro, which may be before
  /// the browser allows sound. Report whether the audio player actually
  /// accepted playback. A rejected attempt is a silent, non-blocking result.
  ///
  /// Playback initiated by an explicit unmute tap skips the 130 ms transition pause and the
  /// preliminary stop await: the web player receives play() directly from the
  /// user's interaction. This is best effort, not an autoplay bypass.
  Future<bool> playWelcome({bool fromUserGesture = false}) =>
      _playVoice('welcome', immediate: fromUserGesture);

  Future<void> onScreenEntered(String id) async {
    await _playVoice(id);
  }

  Future<bool> _playVoice(String id, {bool immediate = false}) async {
    final generation = ++_generation;
    if (_closed || _endingForHome || _muted) return false;
    final clip = clips[id];
    if (clip == null) return false;
    try {
      if (!immediate) {
        await _voice.stop();
        if (_closed || _endingForHome || _muted || generation != _generation) {
          return false;
        }
        await Future<void>.delayed(const Duration(milliseconds: 130));
      }
      if (_closed || _endingForHome || _muted || generation != _generation) {
        return false;
      }
      await _voice.play(clip, volume: 0.82);
      // A late browser play() resolution must not revive the Home flight.
      // When a newer step owns the player, do NOT stop that newer playback.
      if (_closed || _endingForHome || _muted) {
        try { await _voice.stop(); } catch (_) {}
        return false;
      }
      return !_muted && generation == _generation;
    } catch (_) {
      // This can be NotAllowedError on a first-visit browser autoplay.
      // All onboarding steps remain nonblocking, with no fallback button.
      return false;
    }
  }

  Future<void> _playEffect(String asset, double volume,
      {bool immediate = false}) async {
    if (_closed || _endingForHome || _muted) return;
    final generation = ++_effectGeneration;
    try {
      if (!immediate) await _effect.stop();
      if (_closed || _endingForHome || _muted || generation != _effectGeneration) return;
      // Immediate is used only from an actual tap; no await-before-play that
      // would forfeit browser transient user activation.
      await _effect.play(asset, volume: volume);
      if (_closed || _endingForHome || _muted) {
        try { await _effect.stop(); } catch (_) {}
      }
    } catch (_) {
      // Missing/blocked audio is a silent, non-fatal enhancement failure.
    }
  }

  Future<void> finishIntroEffects() async {
    _effectGeneration++;
    final player = _effectPlayer;
    if (player != null) await _safe(player.stop);
  }

  Future<void> playCue(SoftCloudCue cue) async {
    final asset = cueAssets[cue];
    if (asset != null) await _playEffect(asset, cueVolume[cue] ?? .25);
  }

  /// Direct user-gesture first cue, without awaiting an audio stop first.
  /// Keeping this separate preserves the existing injectable playCue API.
  Future<void> primeCueFromGesture(SoftCloudCue cue) async {
    final asset = cueAssets[cue];
    if (asset != null) await _playEffect(asset, cueVolume[cue] ?? .25,
      immediate: true);
  }

  Future<void> continueSound() => _playEffect('sfx/continue.wav', .30);

  Future<void> setMuted(bool value) async {
    _muted = value;
    if (value) {
      _generation++;
      _effectGeneration++;
      await Future.wait<void>([
        _safe(() async { await _voicePlayer?.stop(); }),
        _safe(() async { await _effectPlayer?.stop(); }),
      ]);
    }
  }

  /// Stop both narration and any pending/playing effect before the entirely
  /// silent Let's go! flight. Ordinary Continue and intro cues are unaffected.
  Future<void> stop() async {
    _generation++;
    _effectGeneration++;
    await Future.wait<void>([
      _safe(() async { await _voicePlayer?.stop(); }),
      _safe(() async { await _effectPlayer?.stop(); }),
    ]);
  }

  /// A one-way sound barrier for the entire completion transition. No
  /// previously queued or future narration/effects may resume after the tap.
  /// Both players are muted, stopped and disposed; a new setup session needs
  /// a new OnboardingAudio instance (handled by the root preview reset).
  Future<void> endForHome() {
    _endingForHome = true;
    return _shutdownFuture ??= _shutdownPlayers();
  }

  Future<void> dispose() => _shutdownFuture ??= _shutdownPlayers();

  Future<void> _safe(Future<void> Function() action) async {
    try { await action(); } catch (_) {
      // Plugin teardown/autoplay failures must never trap the user in setup.
    }
  }

  Future<void> _shutdownPlayers() async {
    _closed = true;
    _generation++;
    _effectGeneration++;
    // Request silence from BOTH channels immediately, before awaiting either
    // one. A stop() alone previously allowed a pending web play() to race it.
    await Future.wait<void>([
      _safe(() async { await _voicePlayer?.setVolume(0); }),
      _safe(() async { await _effectPlayer?.setVolume(0); }),
    ]);
    await Future.wait<void>([
      _safe(() async { await _voicePlayer?.stop(); }),
      _safe(() async { await _effectPlayer?.stop(); }),
    ]);
    await Future.wait<void>([
      _safe(() async { await _voicePlayer?.dispose(); }),
      _safe(() async { await _effectPlayer?.dispose(); }),
    ]);
  }
}
