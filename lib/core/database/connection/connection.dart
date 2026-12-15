import 'connection_io.dart' if (dart.library.html) 'connection_web.dart' as impl;
import 'package:drift/drift.dart';
LazyDatabase openConnection() => impl.openConnection();
