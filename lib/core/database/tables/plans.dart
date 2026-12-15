import 'package:drift/drift.dart';

class PlanAllocations extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get targetAmount => real()();
  RealColumn get currentAmount => real().withDefault(const Constant(0))();
  DateTimeColumn get deadline => dateTime()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class PlanAllocationSources extends Table {
  TextColumn get id => text()();
  TextColumn get planId => text()();
  TextColumn get accountId => text()();
  RealColumn get amount => real()();
  DateTimeColumn get allocatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
