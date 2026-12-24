/// حفظ تلقائي JSON ذرّي مع نسخة احتياطية (TECH §3).
///
/// إصلاحات تدقيق 2026-12-24:
/// - الحفظات تُسلسل في طابور واحد (آخر حالة تفوز) ولكل حفظة ملف tmp
///   فريد، فلا سباق نقرات سريعة يدمر الرئيسي والاحتياطي معاً.
/// - لا يُنسخ الرئيسي فوق الاحتياطي إلا بعد التحقق من سلامته
///   (CRC + schema + قيم)، فلا ينتشر الفساد للاحتياطي السليم.
/// - إن فسدت النسختان يُبلَّغ اللاعب بدل تصفير صامت.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/engine.dart';

class SaveRepository {
  SaveRepository([this._dirOverride]);
  final Directory? _dirOverride;

  Future<Directory> _dir() async =>
      _dirOverride ?? await getApplicationDocumentsDirectory();

  Future<File> _file(String name) async => File('${(await _dir()).path}/$name');

  // طابور حفظ تسلسلي: كل عملية تنتظر سابقتها، والخطأ لا يوقف الطابور.
  Future<void> _queue = Future.value();
  int _counter = 0;

  Future<T> _enqueue<T>(Future<T> Function() op) {
    final result = _queue.then((_) => op());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// ينتظر اكتمال كل الحفظات المعلقة (قبل جولة جديدة مثلاً).
  Future<void> flush() => _queue;

  int _crc(String s) {
    var crc = 0xFFFFFFFF;
    for (final b in utf8.encode(s)) {
      crc ^= b;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
      }
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  String _wrap(GameState state) {
    final payload = jsonEncode(state.toJson());
    return jsonEncode({'crc': _crc(payload), 'payload': payload});
  }

  /// يفك ويتحقق (CRC + schema + قيم) أو يرمي.
  GameState _unwrap(String text) {
    final wrapped = jsonDecode(text) as Map<String, dynamic>;
    final payload = wrapped['payload'] as String;
    if (_crc(payload) != wrapped['crc']) {
      throw const FormatException('CRC mismatch');
    }
    return GameState.fromJson(
      (jsonDecode(payload) as Map).cast<String, dynamic>(),
    );
  }

  Future<bool> _isValidSave(File f) async {
    try {
      if (!await f.exists()) return false;
      _unwrap(await f.readAsString());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> save(GameState state) {
    final wrapped = _wrap(state); // لقطة فورية قبل الطابور
    return _enqueue(() async {
      final main = await _file('autosave.json');
      final bak = await _file('autosave.json.bak');
      final stamp = '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
      final tmp = await _file('autosave.$stamp.tmp');
      await tmp.writeAsString(wrapped, flush: true);
      // الاحتياطي لا يُستبدل إلا بنسخة رئيسية سليمة متحقق منها،
      // والنسخ نفسه ذري عبر tmp فريد + rename.
      if (await _isValidSave(main)) {
        final bakTmp = await _file('autosave-bak.$stamp.tmp');
        await main.copy(bakTmp.path);
        await bakTmp.rename(bak.path);
      }
      await tmp.rename(main.path);
    });
  }

  /// يعيد الحالة، أو null إن لا حفظ أصلاً. عند فساد الرئيسي يجرّب
  /// الاحتياطي؛ وإن وُجدت ملفات فاسدة كلها فـ lostSave=true ليُبلَّغ اللاعب.
  Future<({GameState? state, bool fromBackup, bool lostSave})?> load() {
    return _enqueue(() async {
      var sawFile = false;
      for (final (name, isBak) in [
        ('autosave.json', false),
        ('autosave.json.bak', true),
      ]) {
        try {
          final f = await _file(name);
          if (!await f.exists()) continue;
          sawFile = true;
          final state = _unwrap(await f.readAsString());
          return (state: state, fromBackup: isBak, lostSave: false);
        } catch (_) {
          continue; // جرّب النسخة التالية
        }
      }
      if (sawFile) return (state: null, fromBackup: false, lostSave: true);
      return null;
    });
  }

  Future<void> clear() {
    return _enqueue(() async {
      final dir = await _dir();
      await for (final e in dir.list()) {
        if (e is File &&
            (e.path.endsWith('autosave.json') ||
                e.path.endsWith('autosave.json.bak') ||
                e.path.contains('autosave.') && e.path.endsWith('.tmp'))) {
          await e.delete();
        }
      }
    });
  }
}
