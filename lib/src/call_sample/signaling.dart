import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'protocol.dart';

enum SignalingState { ConnectionOpen, ConnectionClosed, ConnectionError }

enum CallState {
  CallStateNew,
  CallStateRinging,
  CallStateInvite,
  CallStateConnected,
  CallStateBye,
}

class _Viewer {
  _Viewer(this.pc, this.session);
  final RTCPeerConnection pc;
  final String session;
  final waitingIce = <RTCIceCandidate>[];
  bool answered = false;
  final created = DateTime.now();
  RTCDataChannel? channel;
  Timer? disconnected;
}

class Signaling {
  Signaling(
    String streamId,
    this.deviceID,
    this.audioDeviceId,
    String room,
    this.quality,
    String wss,
    this.iceServers,
    String password,
    this.customBitrate, [
    String salt = 'vdo.ninja',
  ]) : protocol = PublisherProtocol(streamId, room, password, salt),
       address = socketAddress(wss);

  final PublisherProtocol protocol;
  final Uri address;
  final String deviceID, audioDeviceId;
  final bool quality;
  final List<Map<String, String>> iceServers;
  final int customBitrate;
  final _viewers = <String, _Viewer>{};
  static final _random = Random.secure();
  static String _id() => List.generate(
    12,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  late final String? _from = address.host == 'wss.vdo.ninja' ? null : _id();
  MediaStream? _stream;
  WebSocket? _socket;
  HttpClient? _connecting;
  Timer? _retry;
  int _failures = 0;
  bool active = false;

  void Function(SignalingState)? onSignalingStateChange;
  void Function(CallState)? onCallStateChange;
  void Function(MediaStream)? onLocalStream;
  void Function(Map<String, dynamic>)? onPeersUpdate;

  MediaStream? getLocalStream() => _stream;
  MediaStreamTrack? get _video => _stream?.getVideoTracks().firstOrNull;
  void switchCamera() {
    final track = _video;
    if (track != null) Helper.switchCamera(track);
  }

  void zoomCamera(double value) {
    final track = _video;
    if (track != null) Helper.setZoom(track, value);
  }

  Future<void> setFocusPoint(Point<double> p) async {
    final track = _video;
    if (track != null) await Helper.setFocusPoint(track, p);
  }

  Future<void> setExposurePoint(Point<double> p) async {
    final track = _video;
    if (track != null) await Helper.setExposurePoint(track, p);
  }

  Future<bool> toggleTorch(bool enabled) async {
    final track = _video;
    if (track == null || !await track.hasTorch()) return false;
    await track.setTorch(enabled);
    return true;
  }

  void muteMic() {
    final track = _stream?.getAudioTracks().firstOrNull;
    if (track != null) track.enabled = !track.enabled;
  }

  void toggleVideoMute() {
    final track = _video;
    if (track != null) track.enabled = !track.enabled;
  }

  Future<void> connect() async {
    if (active) return;
    active = true;
    try {
      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': audioDeviceId == 'default'
            ? true
            : {'deviceId': audioDeviceId},
        'video': deviceID == 'microphone'
            ? false
            : {
                'deviceId': deviceID,
                'mandatory': {
                  'minWidth': quality ? 1920 : 1280,
                  'minHeight': quality ? 1080 : 720,
                  'minFrameRate': 30,
                },
              },
      });
      if (!active) {
        await _release(stream);
        return;
      }
      _stream = stream;
      onLocalStream?.call(stream);
      onCallStateChange?.call(CallState.CallStateNew);
      unawaited(_listen());
    } catch (error) {
      if (active) {
        active = false;
        onSignalingStateChange?.call(SignalingState.ConnectionError);
      }
    }
  }

  void _send(Map<String, dynamic> message) {
    if (_socket?.readyState == WebSocket.open) {
      _socket!.add(jsonEncode({...message, if (_from != null) 'from': _from}));
    }
  }

  Future<void> _listen() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _connecting = client;
    WebSocket? socket;
    try {
      socket = await WebSocket.connect(
        address.toString(),
        customClient: client,
      );
      if (!active) return;
      _socket = socket;
      _failures = 0;
      _send({'request': 'seed', 'streamID': protocol.seed});
      if (protocol.room.isNotEmpty) {
        _send({
          'request': 'joinroom',
          'roomid': protocol.room,
          'streamID': protocol.seed,
        });
      }
      onSignalingStateChange?.call(SignalingState.ConnectionOpen);
      // Process signaling in wire order. Creating an offer and setting an
      // answer both involve asynchronous native WebRTC calls.
      await for (final raw in socket) {
        if (!active) break;
        try {
          final message = raw is String ? jsonDecode(raw) : null;
          if (message is Map) await _receive(message);
        } catch (error) {
          debugPrint('Ignoring invalid signaling message: $error');
        }
      }
    } catch (error) {
      if (active) debugPrint('Signaling connection failed: $error');
    } finally {
      _socket = null;
      _connecting = null;
      await socket?.close();
      client.close(force: true);
      if (active) {
        onSignalingStateChange?.call(SignalingState.ConnectionClosed);
        if (_failures < 5) {
          _retry = Timer(Duration(seconds: 1 << _failures++), _listen);
        } else {
          onSignalingStateChange?.call(SignalingState.ConnectionError);
          await close();
        }
      }
    }
  }

  Future<void> _receive(Map msg) async {
    // A hosted server supplies the sender in UUID. A broadcast relay keeps
    // the recipient in UUID and supplies the sender in from.
    if (_from != null &&
        (msg['from'] == _from ||
            (msg['from'] != null &&
                msg['UUID'] != null &&
                msg['UUID'] != _from)))
      return;
    final id = msg['from'] ?? msg['UUID'];
    if (id is! String || id.isEmpty) return;
    if (msg['roomid'] != null && msg['roomid'] != protocol.room) return;
    final request = msg['request'];
    if (request == 'offerSDP' ||
        request == 'play' ||
        (_from != null && request == 'joinroom' && protocol.room.isNotEmpty)) {
      if (request == 'play' && msg['streamID'] != protocol.seed) return;
      if (request == 'offerSDP' &&
          msg['streamID'] != null &&
          msg['streamID'] != protocol.seed)
        return;
      final previous = _viewers[id];
      if (previous != null) {
        if (previous.answered ||
            DateTime.now().difference(previous.created).inSeconds < 10)
          return;
        await _drop(id, previous);
      }
      await _offer(id);
      return;
    }
    final viewer = _viewers[id];
    if (viewer == null ||
        (msg['session'] != null && msg['session'] != viewer.session))
      return;
    if (msg.containsKey('bye') || request == 'bye') {
      await _drop(id, viewer);
    } else if (msg.containsKey('description')) {
      final desc = protocol.decode(msg, 'description');
      if (desc is! Map || desc['sdp'] is! String) return;
      final type = desc['type'];
      if (type != 'answer' && type != 'offer') return;
      if (type == 'answer' &&
          viewer.pc.signalingState !=
              RTCSignalingState.RTCSignalingStateHaveLocalOffer)
        return;
      await viewer.pc.setRemoteDescription(
        RTCSessionDescription(desc['sdp'], type),
      );
      viewer.answered = true;
      for (final ice in viewer.waitingIce.toList()) {
        await _addIce(viewer, ice);
      }
      viewer.waitingIce.clear();
      if (type == 'offer') {
        final answer = await viewer.pc.createAnswer();
        await viewer.pc.setLocalDescription(answer);
        _signal(id, viewer, protocol.encode('description', answer.toMap()));
      }
    } else if (msg.containsKey('candidate') || msg.containsKey('candidates')) {
      if (msg['type'] != null && msg['type'] != 'remote') return;
      final value = protocol.decode(
        msg,
        msg.containsKey('candidates') ? 'candidates' : 'candidate',
      );
      for (final c in value is List ? value : [value]) {
        if (c is! Map || c['candidate'] is! String || c['candidate'] == '')
          continue;
        final mid = c['sdpMid'];
        final index = int.tryParse(c['sdpMLineIndex'].toString());
        if (mid is! String && index == null) continue;
        final ice = RTCIceCandidate(
          c['candidate'],
          mid is String ? mid : null,
          index,
        );
        if (viewer.answered) {
          await _addIce(viewer, ice);
        } else if (viewer.waitingIce.length < 256) {
          viewer.waitingIce.add(ice);
        }
      }
    } else if (msg.containsKey('ping')) {
      _signal(id, viewer, {'pong': msg['ping']});
    }
  }

  Future<void> _addIce(_Viewer viewer, RTCIceCandidate ice) async {
    try {
      await viewer.pc.addCandidate(ice);
    } catch (error) {
      debugPrint('Could not add ICE candidate: $error');
    }
  }

  void _signal(String id, _Viewer viewer, Map<String, dynamic> payload) {
    if (active && identical(_viewers[id], viewer)) {
      _send({
        'UUID': id,
        'session': viewer.session,
        'streamID': protocol.seed,
        ...payload,
      });
    }
  }

  Future<void> _offer(String id) async {
    final stream = _stream;
    if (!active || stream == null) return;
    final pc = await createPeerConnection({
      'sdpSemantics': 'unified-plan',
      'iceServers': iceServers,
    });
    if (!active) {
      await pc.dispose();
      return;
    }
    final viewer = _Viewer(pc, _id());
    _viewers[id] = viewer;
    try {
      pc.onIceCandidate = (ice) {
        if (ice.candidate?.isNotEmpty == true) {
          _signal(id, viewer, {
            'type': 'local',
            ...protocol.encode('candidate', ice.toMap()),
          });
        }
      };
      pc.onConnectionState = (state) {
        if (!identical(_viewers[id], viewer)) return;
        viewer.disconnected?.cancel();
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          onCallStateChange?.call(CallState.CallStateConnected);
          _reportPeers();
        } else if (state ==
                RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          unawaited(_drop(id, viewer));
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          viewer.disconnected = Timer(
            const Duration(seconds: 5),
            () => _drop(id, viewer),
          );
        }
      };
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
      final channel = await pc.createDataChannel(
        'sendChannel',
        RTCDataChannelInit(),
      );
      viewer.channel = channel;
      channel.onMessage = (data) {
        if (data.isBinary || !identical(_viewers[id], viewer)) return;
        try {
          final msg = jsonDecode(data.text);
          if (msg is Map && msg.containsKey('ping')) {
            channel.send(
              RTCDataChannelMessage(jsonEncode({'pong': msg['ping']})),
            );
          }
        } on FormatException {
          return;
        }
      };
      final offer = await pc.createOffer({
        'offerToReceiveAudio': false,
        'offerToReceiveVideo': false,
      });
      await pc.setLocalDescription(offer);
      _signal(id, viewer, protocol.encode('description', offer.toMap()));
      for (final sender in await pc.getSenders()) {
        if (sender.track?.kind != 'video') continue;
        final params = sender.parameters;
        final encodings = params.encodings;
        if (encodings == null || encodings.isEmpty) continue;
        encodings.first.maxBitrate =
            (customBitrate > 0
                ? customBitrate
                : quality
                ? 10000
                : 6000) *
            1000;
        try {
          await sender.setParameters(params);
        } catch (error) {
          debugPrint('Could not set video bitrate: $error');
        }
      }
    } catch (error) {
      await _drop(id, viewer);
      rethrow;
    }
  }

  void _reportPeers() {
    onPeersUpdate?.call({
      'self': _from ?? '',
      'peers': [
        for (final entry in _viewers.entries)
          if (entry.value.pc.connectionState ==
              RTCPeerConnectionState.RTCPeerConnectionStateConnected)
            entry.key,
      ],
    });
  }

  Future<void> _drop(String id, _Viewer viewer) async {
    if (!identical(_viewers[id], viewer)) return;
    _viewers.remove(id);
    viewer.disconnected?.cancel();
    try {
      await viewer.channel?.close();
    } finally {
      try {
        await viewer.pc.close();
      } finally {
        await viewer.pc.dispose();
      }
    }
    if (active) _reportPeers();
  }

  Future<void> _release(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      await track.stop();
    }
    await stream.dispose();
  }

  Future<void> close() async {
    if (!active) return;
    active = false;
    _retry?.cancel();
    for (final entry in _viewers.entries.toList()) {
      _send({'UUID': entry.key, 'session': entry.value.session, 'bye': true});
      await _drop(entry.key, entry.value);
    }
    await _socket?.close();
    _connecting?.close(force: true);
    final stream = _stream;
    _stream = null;
    if (stream != null) await _release(stream);
  }
}
