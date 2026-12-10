import 'package:flutter_test/flutter_test.dart';
import 'package:vdo_ninja/src/call_sample/protocol.dart';

void main() {
  test('matches public browser routing IDs and an AES-CBC known answer', () {
    final publisher = PublisherProtocol(
      'Camera',
      'Studio',
      defaultPassword,
      'vdo.ninja',
    );
    expect(publisher.seed, 'Camera808d64');
    expect(publisher.room, 'da43c31355e739f0');
    const answer = {'type': 'answer', 'sdp': 'test'};
    const envelope = {
      'vector': '000102030405060708090a0b0c0d0e0f',
      'description':
          'e3cbc3ad10ee89125690f59776c972d7dc5105f3872f0e35b867993f55141f23',
    };
    expect(publisher.decode(envelope, 'description'), answer);
    final sent = publisher.encode('description', answer);
    expect(sent['vector'], hasLength(32));
    expect(publisher.decode(sent, 'description'), answer);
  });

  test('disabled passwords preserve routing and single or bundled ICE', () {
    final publisher = PublisherProtocol('Cam One', 'Studio', '0', 'vdo.ninja');
    expect(publisher.seed, 'Cam_One');
    expect(publisher.room, 'Studio');
    const candidate = {'candidate': 'test', 'sdpMid': '0', 'sdpMLineIndex': 0};
    expect(publisher.encode('candidate', candidate), {'candidate': candidate});
    expect(
      publisher.decode({
        'candidates': [candidate],
      }, 'candidates'),
      [candidate],
    );
    expect(
      () => publisher.decode({
        'vector': '00',
        'description': '00',
      }, 'description'),
      throwsFormatException,
    );
  });

  test(
    'viewer links keep the plain stream ID and prompt for custom passwords',
    () {
      Uri link(String p) =>
          viewerLink('Cam One', 'Studio', p, 'vdo.ninja', defaultSocket);
      expect(link(defaultPassword).queryParameters, {
        'view': 'Cam_One',
        'solo': '',
        'room': 'Studio',
      });
      expect(link('0').queryParameters['p'], '0');
      expect(link('secret & spaces').queryParameters['p'], '');
      expect(link('secret & spaces').toString(), isNot(contains('secret')));
      final custom = viewerLink(
        'Cam',
        '',
        '0',
        'studio salt',
        'wss://relay.example/ws?x=1&y=2',
      );
      expect(custom.queryParameters['salt'], 'studio salt');
      expect(custom.queryParameters['wss'], 'relay.example/ws?x=1&y=2');
    },
  );
}
