import 'package:PiliBro/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliBro/grpc/bilibili/pagination.pb.dart';
import 'package:PiliBro/grpc/grpc_req.dart';
import 'package:PiliBro/grpc/url.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:fixnum/fixnum.dart';

abstract final class ReplyGrpc {
  static Future<LoadingState<MainListReply>> mainList({
    required int type,
    required int oid,
    Int64? rpid,
    required Mode mode,
    required String? offset,
  }) => GrpcReq.request(
    GrpcUrl.mainList,
    MainListReq(
      oid: Int64(oid),
      type: Int64(type),
      rpid: rpid,
      mode: mode,
      pagination: offset == null ? null : FeedPagination(offset: offset),
    ),
    MainListReply.fromBuffer,
  );

  static Future<LoadingState<DetailListReply>> detailList({
    required int type,
    required int oid,
    required int root,
    required int rpid,
    required Mode mode,
    required String? offset,
    Map<Int64, ReplyInfo>? removed,
  }) => GrpcReq.request(
    GrpcUrl.detailList,
    DetailListReq(
      oid: Int64(oid),
      type: Int64(type),
      root: Int64(root),
      rpid: Int64(rpid),
      scene: DetailListScene.REPLY,
      mode: mode,
      pagination: offset == null ? null : FeedPagination(offset: offset),
    ),
    DetailListReply.fromBuffer,
  );

  static Future<LoadingState<FoldListResp>> foldList({
    required int type,
    required int oid,
    required FeedPagination pagination,
  }) => GrpcReq.request(
    GrpcUrl.foldList,
    FoldListReq(
      oid: Int64(oid),
      type: Int64(type),
      pagination: pagination,
    ),
    FoldListResp.fromBuffer,
  );

  static Future<LoadingState<DialogListReply>> dialogList({
    required int type,
    required int oid,
    required int root,
    required int dialog,
    required String? offset,
  }) => GrpcReq.request(
    GrpcUrl.dialogList,
    DialogListReq(
      oid: Int64(oid),
      type: Int64(type),
      root: Int64(root),
      dialog: Int64(dialog),
      pagination: offset == null ? null : FeedPagination(offset: offset),
    ),
    DialogListReply.fromBuffer,
  );

  static Future<LoadingState<SearchItemReply>> searchItem({
    required int page,
    required SearchItemType itemType,
    required int oid,
    required int type,
    String? keyword,
  }) {
    return GrpcReq.request(
      GrpcUrl.searchItem,
      SearchItemReq(
        cursor: SearchItemCursorReq(
          next: Int64(page),
          itemType: itemType,
        ),
        oid: Int64(oid),
        type: Int64(type),
        keyword: keyword,
      ),
      SearchItemReply.fromBuffer,
    );
  }

  static Future<LoadingState<TranslateReplyResp>> translateReply({
    required Int64 type,
    required Int64 oid,
    required Int64 rpid,
  }) {
    return GrpcReq.request(
      GrpcUrl.translateReply,
      TranslateReplyReq(
        type: type,
        oid: oid,
        rpids: [rpid],
      ),
      TranslateReplyResp.fromBuffer,
    );
  }
}