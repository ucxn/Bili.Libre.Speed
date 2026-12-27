import 'package:PiliBro/models/user/danmaku_rule.dart';
import 'package:hive_ce/hive.dart';

class RuleFilterAdapter extends TypeAdapter<RuleFilter> {
  @override
  final int typeId = 12;

  @override
  RuleFilter read(BinaryReader reader) {
    final keywords = reader.readStringList();
    reader
      ..readStringList()
      ..readStringList();
    return RuleFilter(keywords);
  }

  @override
  void write(BinaryWriter writer, RuleFilter obj) {
    writer
      ..writeStringList(obj.dmFilterString)
      ..writeStringList(const [])
      ..writeStringList(const []);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuleFilterAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}