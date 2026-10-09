part of '../taglib_dart.dart';

extension IterableExtension<E> on Iterable<E> {
  E? firstWhereOrNull(bool Function(E element) test) {
    for (E element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}

class ID3Frame {
  ID3Frame(this.name, this.data);
  List<int> name;
  List<int> data;
}

class Mp3File {
  Mp3File(this._audioFile) {
    final rawData = _audioFile._rawData;
    int mpegFrameIndex = findFirstMpegFrame(rawData);

    if (mpegFrameIndex > 10) {
      List<int> head = rawData.sublist(0, 10);

      if (head[0] == 'I'.codeUnitAt(0) &&
          head[1] == 'D'.codeUnitAt(0) &&
          head[2] == '3'.codeUnitAt(0)) {
        int version = head[3];
        int tagSize = 0;

        if (version == 2) {
          tagSize =
              (head[6] << 24) | (head[7] << 16) | (head[8] << 8) | head[9];
        } else {
          tagSize =
              (head[6] << 21) | (head[7] << 14) | (head[8] << 7) | head[9];
        }

        if (tagSize != 0) {
          List<int> tagData = rawData.sublist(10, 10 + tagSize);
          int i = 0;
          while (i < tagData.length - 10) {
            if (tagData[i] == 0) break;
            int frameSize = 0;
            if (version == 2) {
              frameSize =
                  (tagData[i + 3] << 16) |
                  (tagData[i + 4] << 8) |
                  tagData[i + 5];
              _frames.add(
                ID3Frame(
                  tagData.sublist(i, i + 3),
                  tagData.sublist(i + 6, i + 6 + frameSize),
                ),
              );
              i += frameSize + 6;
            } else if (version == 3) {
              frameSize =
                  (tagData[i + 4] << 24) |
                  (tagData[i + 5] << 16) |
                  (tagData[i + 6] << 8) |
                  tagData[i + 7];
              _frames.add(
                ID3Frame(
                  tagData.sublist(i, i + 4),
                  tagData.sublist(i + 10, i + 10 + frameSize),
                ),
              );
              i += frameSize + 10;
            } else if (version == 4) {
              frameSize =
                  (tagData[i + 4] << 21) |
                  (tagData[i + 5] << 14) |
                  (tagData[i + 6] << 7) |
                  tagData[i + 7];
              _frames.add(
                ID3Frame(
                  tagData.sublist(i, i + 4),
                  tagData.sublist(i + 10, i + 10 + frameSize),
                ),
              );
              i += frameSize + 10;
            }
          }
        }
      }
    }
  }

  final AudioFile _audioFile;

  final List<ID3Frame> _frames = [];

  int findFirstMpegFrame(List<int> rawData) {
    for (int i = 0; i < rawData.length - 1; i++) {
      if (rawData[i] == 0xFF && (rawData[i + 1] & 0xE0) == 0xE0) {
        return i;
      }
    }
    return -1;
  }

  void save() {
    List<int> head = 'ID3'.codeUnits + [0x04, 0x00, 0x00];
    List<int> tagData = [];
    for (var element in _frames) {
      List<int> frameData = [];
      frameData.addAll(element.name);
      int frameSize = element.data.length;
      frameData.add((frameSize >> 21) & 0x7F);
      frameData.add((frameSize >> 14) & 0x7F);
      frameData.add((frameSize >> 7) & 0x7F);
      frameData.add(frameSize & 0x7F);
      frameData += [0x00, 0x00]; // Flags
      frameData += element.data;
      tagData.addAll(frameData);
    }
    int tagSize = tagData.length;
    head.add((tagSize >> 21) & 0x7F);
    head.add((tagSize >> 14) & 0x7F);
    head.add((tagSize >> 7) & 0x7F);
    head.add(tagSize & 0x7F);
    int mpegFrameIndex = findFirstMpegFrame(_audioFile._rawData);
    _audioFile._rawData =
        head + tagData + _audioFile._rawData.sublist(mpegFrameIndex);
  }

  String? getTitle() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TIT2'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getArtist() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TPE1'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getAlbum() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TALB'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getAlbumArtist() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TPE2'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getLyric() {
    // 1. USLT / ULT（非同步歌词，最标准的存放位置）
    for (final frame in _frames) {
      if (listEquals(frame.name, 'USLT'.codeUnits) ||
          listEquals(frame.name, 'ULT'.codeUnits)) {
        final lyric = _parseUslt(frame.data);

        if (lyric != null && lyric.trim().isNotEmpty) {
          return lyric;
        }
      }
    }

    // 2. SYLT（同步歌词，只取文本行，忽略时间戳）
    for (final frame in _frames) {
      if (listEquals(frame.name, 'SYLT'.codeUnits)) {
        final lyric = _parseSylt(frame.data);

        if (lyric != null && lyric.trim().isNotEmpty) {
          return lyric;
        }
      }
    }

    // 3. TXXX 描述为 LYRICS 的自定义帧（Picard 等工具的写法）
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TXXX'.codeUnits)) {
        final lyric = _parseTxxxLyrics(frame.data);

        if (lyric != null && lyric.trim().isNotEmpty) {
          return lyric;
        }
      }
    }

    // 4. 文件尾部的 APEv2 标签（Mp3tag 的常见写法）
    final apeLyric = _readApeLyrics();

    if (apeLyric != null && apeLyric.trim().isNotEmpty) {
      return apeLyric;
    }

    return null;
  }

    /// 解析 USLT / ULT 帧。
  ///
  /// 帧结构：编码(1) + 语言(3) + 内容描述(编码字符串，空字符结尾) + 歌词文本。
  ///
  /// 修复原实现写死偏移的问题：描述字段长度不固定，
  /// 必须按编码找到空终止符后再读正文。
  String? _parseUslt(List<int> data) {
    if (data.length < 5) {
      return null;
    }

    final encoding = data[0];

    // data[1..3] 为语言码，跳过
    final textStart = _encodedStringEnd(data, 4, encoding);

    if (textStart == null || textStart >= data.length) {
      return null;
    }

    return _decodeText(data.sublist(textStart), encoding);
  }

  /// 解析 SYLT（同步歌词）帧，只取文本行，忽略时间戳。
  ///
  /// 帧结构：编码(1) + 语言(3) + 内容描述(编码字符串) + 时间戳格式(1)
  ///        + 内容类型(1) + 重复的 [文本行(编码字符串) + 时间戳(4)]
  String? _parseSylt(List<int> data) {
    if (data.length < 6) {
      return null;
    }

    final encoding = data[0];

    final descEnd = _encodedStringEnd(data, 4, encoding);

    if (descEnd == null) {
      return null;
    }

    // 跳过时间戳格式(1) + 内容类型(1)
    var pos = descEnd + 2;

    final lines = <String>[];

    while (pos < data.length) {
      final terminatorLength = _terminatorLength(encoding);

      final lineEnd = _encodedStringEnd(data, pos, encoding);

      if (lineEnd == null) {
        break;
      }

      // 去掉行尾的空字符
      final text = _decodeText(
        data.sublist(pos, lineEnd - terminatorLength),
        encoding,
      );

      if (text != null && text.trim().isNotEmpty) {
        lines.add(text);
      }

      // 跳过 4 字节时间戳
      pos = lineEnd + 4;
    }

    if (lines.isEmpty) {
      return null;
    }

    return lines.join('\n');
  }

  /// 解析 TXXX 帧，仅当描述为 LYRICS 时返回值。
  ///
  /// 帧结构：编码(1) + 描述(编码字符串) + 值。
  String? _parseTxxxLyrics(List<int> data) {
    if (data.isEmpty) {
      return null;
    }

    final encoding = data[0];
    final terminatorLength = _terminatorLength(encoding);

    final descEnd = _encodedStringEnd(data, 1, encoding);

    if (descEnd == null || descEnd >= data.length) {
      return null;
    }

    final description = _decodeText(
      data.sublist(1, descEnd - terminatorLength),
      encoding,
    );

    if (description == null) {
      return null;
    }

    final normalized = description.trim().toUpperCase();

    if (normalized != 'LYRICS' && normalized != 'UNSYNCED LYRICS') {
      return null;
    }

    return _decodeText(data.sublist(descEnd), encoding);
  }

  /// 在文件尾部的 APEv2 标签中查找 Lyrics 项。
  String? _readApeLyrics() {
    const footerSize = 32;

    final rawData = _audioFile._rawData;

    if (rawData.length < footerSize) {
      return null;
    }

    final footerStart = rawData.length - footerSize;
    final footer = rawData.sublist(footerStart);

    if (!listEquals(footer.sublist(0, 8), 'APETAGEX'.codeUnits)) {
      return null;
    }

    final tagSize = _int32LE(footer, 12);
    final itemCount = _int32LE(footer, 16);
    final flags = _int32LE(footer, 20);
    final hasHeader = (flags & 0x80000000) != 0;

    var pos = rawData.length - tagSize;

    if (pos < 0) {
      return null;
    }

    // 存在头部时跳过 32 字节头部
    if (hasHeader) {
      pos += footerSize;
    }

    for (var i = 0; i < itemCount && pos < footerStart; i++) {
      if (pos + 8 > footerStart) {
        break;
      }

      // 每项：值大小(4) + 标志(4) + 键名(空字符结尾 ASCII) + 值
      final valueSize = _int32LE(rawData, pos);
      pos += 8;

      final keyEnd = _indexOfByte(rawData, 0x00, pos, footerStart);

      if (keyEnd == -1) {
        break;
      }

      final key = String.fromCharCodes(
        rawData.sublist(pos, keyEnd),
      ).toUpperCase();

      pos = keyEnd + 1;

      if (pos + valueSize > footerStart) {
        break;
      }

      final value = rawData.sublist(pos, pos + valueSize);

      pos += valueSize;

      if (key == 'LYRICS') {
        return utf8.decode(value, allowMalformed: true);
      }
    }

    return null;
  }

  /// 查找从 [start] 开始的编码字符串的结束位置
  ///（返回空字符之后的位置），找不到返回 null。
  int? _encodedStringEnd(List<int> data, int start, int encoding) {
    if (encoding == 0x01 || encoding == 0x02) {
      // UTF-16：以 0x00 0x00 结尾，按 2 字节步进保持对齐
      var i = start;

      while (i + 1 < data.length) {
        if (data[i] == 0 && data[i + 1] == 0) {
          return i + 2;
        }

        i += 2;
      }

      return null;
    }

    // Latin1 / UTF-8：以 0x00 结尾
    final index = data.indexOf(0x00, start);

    if (index == -1) {
      return null;
    }

    return index + 1;
  }

  /// 对应编码的字符串空终止符长度。
  int _terminatorLength(int encoding) {
    return (encoding == 0x01 || encoding == 0x02) ? 2 : 1;
  }

  /// 按 ID3 文本编码解码，自动处理 UTF-16 的 BOM。
  ///
  /// 复用已有的 readLatin1 / readUtf16LeString /
  /// readUtf16BeString / readUtf8String。
  String? _decodeText(List<int> data, int encoding) {
    if (data.isEmpty) {
      return null;
    }

    switch (encoding) {
      case 0x00:
        return readLatin1(data);

      case 0x01:
        // 带 BOM 按 BOM 判断字节序，否则按 ID3 规范默认 UTF-16LE
        if (data.length >= 2 && data[0] == 0xFF && data[1] == 0xFE) {
          return readUtf16LeString(data.sublist(2));
        }

        if (data.length >= 2 && data[0] == 0xFE && data[1] == 0xFF) {
          return readUtf16BeString(data.sublist(2));
        }

        return readUtf16LeString(data);

      case 0x02:
        return readUtf16BeString(data);

      case 0x03:
        return readUtf8String(data);

      default:
        return null;
    }
  }

  /// 读取 4 字节小端整数。
  int _int32LE(List<int> data, int offset) {
    return data[offset] |
        (data[offset + 1] << 8) |
        (data[offset + 2] << 16) |
        (data[offset + 3] << 24);
  }

  /// 在 [start, end) 范围内查找字节，找不到返回 -1。
  int _indexOfByte(List<int> data, int byte, int start, int end) {
    for (var i = start; i < end && i < data.length; i++) {
      if (data[i] == byte) {
        return i;
      }
    }

    return -1;
  }

  String? getComment() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'COMM'.codeUnits)) {
        switch (frame.data.first) {
          case 0x00:
            return readLatin1(frame.data.sublist(5));
          case 0x01:
            return readUtf16LeString(frame.data.sublist(8));
          case 0x02:
            return readUtf16BeString(frame.data.sublist(8));
          case 0x03:
            return readUtf8String(frame.data.sublist(5));
        }
      }
    }
    return null;
  }

  String? getGenre() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TCON'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  Uint8List? getCover() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'APIC'.codeUnits)) {
        int mimeEnd = frame.data.indexOf(0, 1);
        int descriptionEnd = frame.data.indexOf(0, mimeEnd + 2);
        if ((frame.data[0] == 0x01) | (frame.data[0] == 0x02)) {
          descriptionEnd += 1;
        }
        return Uint8List.fromList(frame.data.sublist(descriptionEnd + 1));
      }
    }
    return null;
  }

  String? getTrack() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TRCK'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getCD() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TPOS'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getYear() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TYER'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String? getEncoder() {
    for (final frame in _frames) {
      if (listEquals(frame.name, 'TENC'.codeUnits)) {
        return defaultReading(frame.data);
      }
    }
    return null;
  }

  String readLatin1(List<int> byteList) {
    return String.fromCharCodes(byteList);
  }

  String readUtf16LeString(List<int> byteList) {
    List<int> utf16LeString = List.generate(
      (byteList.length / 2).ceil(),
      (index) => 0,
    );
    for (int i = 0; i < byteList.length; i++) {
      if (i % 2 == 0) {
        utf16LeString[i ~/ 2] = byteList[i];
      } else {
        utf16LeString[i ~/ 2] |= byteList[i] << 8;
      }
    }
    return String.fromCharCodes(utf16LeString);
  }

  String readUtf16BeString(List<int> byteList) {
    List<int> utf16BeString = List.generate(
      (byteList.length / 2).ceil(),
      (index) => 0,
    );
    for (int i = 0; i < byteList.length; i++) {
      if (i % 2 == 0) {
        utf16BeString[i ~/ 2] = byteList[i] << 8;
      } else {
        utf16BeString[i ~/ 2] |= byteList[i];
      }
    }
    return String.fromCharCodes(utf16BeString);
  }

  String readUtf8String(List<int> byteList) {
    int end = byteList.indexWhere((element) => element == 0x00);
    if (end == -1) end = byteList.length;
    return utf8.decode(byteList.sublist(0, end));
  }

  String defaultReading(List<int> byteList) {
    if (byteList.length > 1) {
      switch (byteList.first) {
        case 0x00:
          return readLatin1(byteList.sublist(1));
        case 0x01:
          return readUtf16LeString(byteList.sublist(1));
        case 0x02:
          return readUtf16BeString(byteList.sublist(1));
        case 0x03:
          return readUtf8String(byteList.sublist(1));
        default:
          return '';
      }
    } else {
      return '';
    }
  }

  // String txxxReading(List<int> byteList) {
  //   if (byteList.length > 2) {
  //     if (byteList.first == 0x00) return (readLatin1(byteList.sublist(2)));
  //     if (byteList.first == 0x01) {
  //       return (readUtf16LeString(byteList.sublist(2)));
  //     }
  //     if (byteList.first == 0x02) {
  //       return (readUtf16BeString(byteList.sublist(2)));
  //     }
  //     return '';
  //   } else {
  //     return '';
  //   }
  // }

  // String wxxxReading(List<int> byteList) {
  //   if (byteList.length > 2) {
  //     if (byteList.first == 0x00) return (readLatin1(byteList.sublist(2)));
  //     if (byteList.first == 0x01) {
  //       return (readUtf16LeString(byteList.sublist(2)));
  //     }
  //     if (byteList.first == 0x02) {
  //       return (readUtf16BeString(byteList.sublist(2)));
  //     }
  //     return '';
  //   } else {
  //     return '';
  //   }
  // }

  void setTitle(String? title) {
    if (title != null) {
      var data = [0x03] + utf8.encode(title) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TIT2'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TIT2'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TIT2'.codeUnits),
        ),
      );
    }
  }

  void setArtist(String? artist) {
    if (artist != null) {
      var data = [0x03] + utf8.encode(artist) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TPE1'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TPE1'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TPE1'.codeUnits),
        ),
      );
    }
  }

  void setAlbum(String? album) {
    if (album != null) {
      var data = [0x03] + utf8.encode(album) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TALB'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TALB'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TALB'.codeUnits),
        ),
      );
    }
  }

  void setAlbumArtist(String? albumArtist) {
    if (albumArtist != null) {
      var data = [0x03] + utf8.encode(albumArtist) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TPE2'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TPE2'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TPE2'.codeUnits),
        ),
      );
    }
  }

  void setLyric(String? lyric) {
    if (lyric != null) {
      var data =
          [0x03] + [0x00, 0x00, 0x00] + [0x00] + utf8.encode(lyric) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'USLT'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('USLT'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'USLT'.codeUnits),
        ),
      );
    }
  }

  void setComment(String? comment) {
    if (comment != null) {
      var data = [0x03] + utf8.encode(comment) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'COMM'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('COMM'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'COMM'.codeUnits),
        ),
      );
    }
  }

  void setGenre(String? genre) {
    if (genre != null) {
      var data = [0x03] + utf8.encode(genre) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TCON'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TCON'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TCON'.codeUnits),
        ),
      );
    }
  }

  void setCover(Uint8List? cover) {
    if (cover != null) {
      bool format = listEquals(cover.sublist(0, 2), [
        0xff,
        0xd8,
      ]); // JPG starts with 0xff 0xd8, PNG starts with 0x89 0x50
      var data = [0x03];
      if (format) {
        data +=
            'image/'.codeUnits +
            'jpg'.codeUnits +
            [0x00, 0x00, 0x00] +
            cover +
            [0x00];
      } else {
        data +=
            'image/'.codeUnits +
            'png'.codeUnits +
            [0x00, 0x00, 0x00] +
            cover +
            [0x00];
      }
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'APIC'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('APIC'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'APIC'.codeUnits),
        ),
      );
    }
  }

  void setTrack(String? track) {
    if (track != null) {
      var data = [0x03] + utf8.encode(track) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TRCK'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TRCK'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TRCK'.codeUnits),
        ),
      );
    }
  }

  void setCD(String? cd) {
    if (cd != null) {
      var data = [0x03] + utf8.encode(cd) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TPOS'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TPOS'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TPOS'.codeUnits),
        ),
      );
    }
  }

  void setYear(String? year) {
    if (year != null) {
      var data = [0x03] + utf8.encode(year) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TYER'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TYER'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TYER'.codeUnits),
        ),
      );
    }
  }

  void setEncoder(String? encoder) {
    if (encoder != null) {
      var data = [0x03] + utf8.encode(encoder) + [0x00];
      _frames
          .firstWhere(
            (frame) => listEquals(frame.name, 'TENC'.codeUnits),
            orElse: () {
              _frames.add(ID3Frame('TENC'.codeUnits, List.empty()));
              return _frames.last;
            },
          )
          .data = data;
    } else {
      _frames.remove(
        _frames.firstWhereOrNull(
          (frame) => listEquals(frame.name, 'TENC'.codeUnits),
        ),
      );
    }
  }
}
