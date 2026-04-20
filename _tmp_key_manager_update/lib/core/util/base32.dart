import 'dart:typed_data';

const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

String base32Encode(Uint8List bytes) {
  if (bytes.isEmpty) return '';
  final output = StringBuffer();
  int buffer = 0;
  int bitsLeft = 0;
  for (final b in bytes) {
    buffer = (buffer << 8) | (b & 0xff);
    bitsLeft += 8;
    while (bitsLeft >= 5) {
      final index = (buffer >> (bitsLeft - 5)) & 0x1f;
      bitsLeft -= 5;
      output.write(_alphabet[index]);
    }
  }
  if (bitsLeft > 0) {
    final index = (buffer << (5 - bitsLeft)) & 0x1f;
    output.write(_alphabet[index]);
  }
  return output.toString();
}

String groupEvery(String input, int group, {String sep = '-'}) {
  final out = StringBuffer();
  for (int i = 0; i < input.length; i++) {
    if (i > 0 && i % group == 0) out.write(sep);
    out.write(input[i]);
  }
  return out.toString();
}
