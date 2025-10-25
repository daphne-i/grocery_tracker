// lib/data/db/di.dart
import 'dart:io';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'app_db.dart';

// This is a global instance of your database
late AppDb db;

// This function initializes the database
Future<void> initDb() async {
  final dbFolder = await getApplicationDocumentsDirectory();
  final file = File(p.join(dbFolder.path, 'db.sqlite'));
  final executor = NativeDatabase(file);
  db = AppDb(executor);
}
