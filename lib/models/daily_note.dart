import 'package:isar_community/isar.dart';

part 'daily_note.g.dart';

/// User-authored scratchpad note keyed by its local calendar date.
@collection
class DailyNote {
  Id id = Isar.autoIncrement;

  @Index(unique: true)
  late String dateKey;

  String text = '';
  int syncRevision = 0;
  int baseRevision = 0;
  bool localOnlyChange = false;
  bool isDeleted = false;
  late DateTime updatedAt;
}
