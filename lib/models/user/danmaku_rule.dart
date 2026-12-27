import 'package:PiliBro/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliBro/models/user/danmaku_block.dart';

class RuleFilter {
  List<String> dmFilterString = [];

  int get count => dmFilterString.length;

  RuleFilter(this.dmFilterString);

  RuleFilter.fromRuleTypeEntries(List<List<SimpleRule>> rules)
    : dmFilterString = rules[0].map((e) => e.filter).toList();

  RuleFilter.empty();

  bool remove(DanmakuElem elem) =>
      dmFilterString.any(elem.content.contains);
}