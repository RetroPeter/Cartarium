import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Was der Hörbuch-Player für Tasten außerhalb der App bereitstellt
abstract interface class PlayerControls {
  Future<void> skipBy(Duration offset);
  Future<void> nextSection();
  Future<void> previousSection();
}

/// Verbindet den Hörbuch-Player mit Benachrichtigung, Sperrbildschirm,
/// Kontrollzentrum und Kopfhörertasten.
class PlayerAudioHandler extends BaseAudioHandler {
  PlayerAudioHandler._();

  /// Sprungweite für Sperrbildschirm, Benachrichtigung und die Tasten im Player
  static const step = Duration(seconds: 30);
  static PlayerAudioHandler? instance;

  // Android 13+ zeigt Spulen nur als eigene Aktionen; iOS nutzt rewind/fastForward
  static final _back = MediaControl.custom(
    androidIcon: 'drawable/cartarium_replay_30',
    label: '-30 s',
    name: 'back',
  );
  static final _forward = MediaControl.custom(
    androidIcon: 'drawable/cartarium_forward_30',
    label: '+30 s',
    name: 'forward',
  );

  static Future<void> init() async {
    instance = await AudioService.init(
      builder: PlayerAudioHandler._,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'de.retropeter.cartarium.audio',
        androidNotificationChannelName: 'Cartarium',
        androidNotificationOngoing: true,
        rewindInterval: step,
        fastForwardInterval: step,
      ),
    );
  }

  AudioPlayer? _player;
  PlayerControls? _controls;
  final _subs = <StreamSubscription<Object?>>[];

  void attach(AudioPlayer player, PlayerControls controls) {
    detach();
    _player = player;
    _controls = controls;
    _subs
      ..add(
        player.playbackEventStream.listen(
          (_) => _broadcast(),
          onError: (Object _) {},
        ),
      )
      ..add(player.playingStream.listen((_) => _broadcast()))
      ..add(player.sequenceStateStream.listen((_) => _updateItem()))
      ..add(player.durationStream.listen((_) => _updateItem()));
  }

  /// Beim Verlassen des Players verschwinden Benachrichtigung und Steuerung
  void detach() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _player = null;
    _controls = null;
    playbackState.add(PlaybackState());
  }

  void _updateItem() {
    final p = _player;
    final tag = p?.sequenceState.currentSource?.tag;
    if (p == null || tag is! MediaItem) return;
    mediaItem.add(tag.copyWith(duration: p.duration));
  }

  void _broadcast() {
    final p = _player;
    if (p == null) return;
    playbackState.add(
      PlaybackState(
        controls: [
          _back,
          if (p.playing) MediaControl.pause else MediaControl.play,
          _forward,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.rewind,
          MediaAction.fastForward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (p.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: p.playing,
        updatePosition: p.position,
        bufferedPosition: p.bufferedPosition,
        speed: p.speed,
        queueIndex: p.currentIndex,
      ),
    );
  }

  @override
  Future<void> play() async => _player?.play();

  @override
  Future<void> pause() async => _player?.pause();

  @override
  Future<void> stop() async => _player?.pause();

  @override
  Future<void> seek(Duration position) async => _player?.seek(position);

  @override
  Future<void> rewind() async => _controls?.skipBy(-step);

  @override
  Future<void> fastForward() async => _controls?.skipBy(step);

  @override
  Future<void> skipToNext() async => _controls?.nextSection();

  @override
  Future<void> skipToPrevious() async => _controls?.previousSection();

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) =>
      name == 'back' ? rewind() : fastForward();
}
