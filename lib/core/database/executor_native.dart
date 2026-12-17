import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// قاعدة البيانات على الهاتف: ملف SQLite في مجلد التطبيق.
QueryExecutor openAppExecutor() => driftDatabase(name: 'nisbati');
