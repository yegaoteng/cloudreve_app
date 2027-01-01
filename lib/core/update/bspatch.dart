import 'dart:typed_data';

import 'package:archive/archive.dart';

/// BSDIFF40 差分包合成（bspatch 的纯 Dart 实现）。
///
/// 格式：`BSDIFF40` + 3 个 offtin 长度（ctrl / diff 流的 bzip2 长度、
/// 新文件大小），随后依次是三段独立 bzip2 流：ctrl（每 24 字节一组
/// offtin 三元组）、diff、extra。按 ctrl 把 diff 加到旧包对应位置，
/// 再追加 extra，得到与完整新包逐字节一致的产物。
class BsPatch {
  const BsPatch._();

  static const int _headerSize = 32;

  static Uint8List apply(Uint8List oldBytes, Uint8List patch) {
    if (patch.length < _headerSize) {
      throw const FormatException('差分包过短');
    }
    final magic = String.fromCharCodes(patch.sublist(0, 8));
    if (magic != 'BSDIFF40') {
      throw const FormatException('不是 BSDIFF40 差分包');
    }
    final ctrlLen = _offtin(patch, 8);
    final diffLen = _offtin(patch, 16);
    final newSize = _offtin(patch, 24);
    if (ctrlLen < 0 || diffLen < 0 || newSize < 0) {
      throw const FormatException('差分包头部非法');
    }
    final diffStart = _headerSize + ctrlLen;
    final extraStart = diffStart + diffLen;
    if (extraStart > patch.length) {
      throw const FormatException('差分包数据不完整');
    }

    final ctrl = _bunzip2(patch.sublist(_headerSize, diffStart));
    final diff = _bunzip2(patch.sublist(diffStart, extraStart));
    final extra = _bunzip2(patch.sublist(extraStart));

    final out = Uint8List(newSize);
    var ctrlPos = 0;
    var diffPos = 0;
    var extraPos = 0;
    var oldPos = 0;
    var newPos = 0;

    while (newPos < newSize) {
      if (ctrlPos + 24 > ctrl.length) {
        throw const FormatException('差分包控制流不完整');
      }
      final x = _offtin(ctrl, ctrlPos);
      final y = _offtin(ctrl, ctrlPos + 8);
      final z = _offtin(ctrl, ctrlPos + 16);
      ctrlPos += 24;
      if (x < 0 || y < 0) throw const FormatException('差分包控制值非法');
      if (newPos + x + y > newSize) {
        throw const FormatException('差分包输出越界');
      }
      if (diffPos + x > diff.length || extraPos + y > extra.length) {
        throw const FormatException('差分包数据流不完整');
      }
      if (oldPos + x > oldBytes.length) {
        throw const FormatException('旧安装包与差分包不匹配');
      }
      for (var i = 0; i < x; i++) {
        out[newPos + i] =
            (oldBytes[oldPos + i] + diff[diffPos + i]) & 0xff;
      }
      diffPos += x;
      newPos += x;
      oldPos += x;
      for (var i = 0; i < y; i++) {
        out[newPos + i] = extra[extraPos + i];
      }
      extraPos += y;
      newPos += y;
      oldPos += z;
      if (oldPos < 0) throw const FormatException('差分包旧包偏移非法');
    }
    return out;
  }

  /// bzip2 解压单段流。
  static Uint8List _bunzip2(List<int> data) {
    final decoded = BZip2Decoder().decodeBytes(data);
    return Uint8List.fromList(decoded);
  }

  /// bsdiff 的 offtin：低 7 字节小端幅值，最高字节的 0x80 为符号位。
  static int _offtin(List<int> buf, int offset) {
    if (offset + 8 > buf.length) throw const FormatException('差分包偏移越界');
    var value = buf[offset + 7] & 0x7f;
    for (var i = 6; i >= 0; i--) {
      value = value * 256 + buf[offset + i];
    }
    return (buf[offset + 7] & 0x80) != 0 ? -value : value;
  }
}
