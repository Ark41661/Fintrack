import 'package:drift/drift.dart';

class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => text()();
  RealColumn get initialBalance => real().withDefault(const Constant(0))();
  TextColumn get icon => text().withDefault(const Constant('account_balance'))();
  IntColumn get color => integer().withDefault(const Constant(0xFF2196F3))();
  TextColumn get accountNumber => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
