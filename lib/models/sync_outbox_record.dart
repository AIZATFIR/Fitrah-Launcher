import 'package:isar_community/isar.dart';

part 'sync_outbox_record.g.dart';

/// Durable local copy of a versioned sync operation awaiting acknowledgement.
@collection
class SyncOutboxRecord {
  Id id = Isar.autoIncrement;

  @Index(unique: true)
  late String operationId;

  String? ownerUid;

  String state = 'pending';

  late String encodedOperation;
}
