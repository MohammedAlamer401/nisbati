import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// قاعدة البيانات على الويب: SQLite (wasm) تُحفظ في IndexedDB داخل المتصفح.
///
/// تعمل في الخيط الرئيسي دون عامل (worker)، لأن Safari على iPhone لا يدعم
/// العامل المشترك بالصيغة التي يتطلبها Drift. الثمن: تبويب واحد في كل مرة.
/// الملف `web/sqlite3.wasm` يلزم أن يطابق إصدار حزمة sqlite3.
QueryExecutor openAppExecutor() => LazyDatabase(() async {
      final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
      final fileSystem = await IndexedDbFileSystem.open(dbName: 'nisbati');
      sqlite3.registerVirtualFileSystem(fileSystem, makeDefault: true);
      return WasmDatabase(sqlite3: sqlite3, path: '/nisbati.db', fileSystem: fileSystem);
    });
