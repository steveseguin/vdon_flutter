import 'dart:convert';
import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as aes;

const defaultPassword = 'someEncryptionKey123';
const defaultSocket = 'wss://wss.vdo.ninja:443';

String cleanId(String id) => id.replaceAll(RegExp('[^A-Za-z0-9_]'), '_');

bool passwordEnabled(String password) =>
    !{'', '0', 'false', 'off'}.contains(password.trim().toLowerCase());

Uri viewerLink(
  String id,
  String room,
  String password,
  String salt,
  String wss, {
  bool tiktok = false,
}) {
  return Uri.https('vdo.ninja', '/', {
    'view': cleanId(id),
    if (room.isNotEmpty) ...{'solo': '', 'room': cleanId(room)},
    if (!passwordEnabled(password))
      'p': '0'
    else if (password != defaultPassword)
      'p': '', // Prompt for the shared password.
    if (salt != 'vdo.ninja') 'salt': salt,
    if (tiktok || (wss.isNotEmpty && wss != defaultSocket))
      'wss': socketAddress(
        wss,
        tiktok: tiktok,
      ).toString().replaceFirst('wss://', ''),
  });
}

Uri socketAddress(String address, {bool tiktok = false}) {
  var value = address.trim();
  if (value.isEmpty) value = defaultSocket;
  final uri = Uri.parse(value.contains('://') ? value : 'wss://$value');
  if (!tiktok) return uri;
  if (uri.host == 'wss.vdo.ninja')
    return uri.replace(host: 'wss-tiktok.vdo.ninja');
  return uri.replace(queryParameters: {...uri.queryParameters, 'tiktok': '1'});
}

// VDO.Ninja hashes the stream password and the room separately. Only SDP and
// ICE payloads are encrypted. The signaling service needs the routing fields.
class PublisherProtocol {
  PublisherProtocol(String id, String room, String password, String salt)
    : streamId = cleanId(id),
      roomId = cleanId(room),
      _phrase = passwordEnabled(password)
          ? Uri.encodeComponent(password.trim()) + salt
          : '';

  final String streamId;
  final String roomId;
  final String _phrase;
  String _hash(String text, int digits) =>
      sha256.convert(utf8.encode(text)).toString().substring(0, digits);
  String get seed => streamId + (_phrase.isEmpty ? '' : _hash(_phrase, 6));
  String get room =>
      roomId.isEmpty || _phrase.isEmpty ? roomId : _hash(roomId + _phrase, 16);

  late final _cipher = aes.Encrypter(
    aes.AES(
      aes.Key(Uint8List.fromList(sha256.convert(utf8.encode(_phrase)).bytes)),
      mode: aes.AESMode.cbc,
    ),
  );

  Map<String, dynamic> encode(String field, Object value) {
    if (_phrase.isEmpty) return {field: value};
    final iv = aes.IV.fromSecureRandom(16);
    return {
      field: hex.encode(_cipher.encrypt(jsonEncode(value), iv: iv).bytes),
      'vector': hex.encode(iv.bytes),
    };
  }

  dynamic decode(Map message, String field) {
    final value = message[field];
    if (message['vector'] != null) {
      if (_phrase.isEmpty || value is! String)
        throw const FormatException('Unexpected encrypted payload');
      return jsonDecode(
        _cipher.decrypt(
          aes.Encrypted.fromBase16(value),
          iv: aes.IV.fromBase16(message['vector']),
        ),
      );
    }
    return value is String ? jsonDecode(value) : value;
  }
}
