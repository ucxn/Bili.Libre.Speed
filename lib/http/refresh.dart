import 'package:PiliBro/http/api.dart';
import 'package:PiliBro/http/init.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/utils/accounts/account.dart';
import 'package:PiliBro/utils/app_sign.dart';
import 'package:dio/dio.dart' show Options;

abstract final class RefreshHttp {
  static Future<LoadingState<Map>> oauthInfo(LoginAccount account) async {
    final params = <String, dynamic>{
      'access_key': account.accessKey,
    };
    AppSign.appSign(params, account.app);
    final res = await Request().get(
      Api.oauthInfo,
      queryParameters: params,
      options: Options(extra: {'account': account}),
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data'] as Map);
    }
    return Error(res.data['message']);
  }

  static Future<LoadingState<Map>> refreshToken(LoginAccount account) async {
    final params = <String, dynamic>{
      'access_key': account.accessKey,
      'refresh_token': account.refresh,
    };
    AppSign.appSign(params, account.app);
    final res = await Request().post(
      Api.refreshToken,
      queryParameters: params,
      options: Options(extra: {'account': account}),
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data'] as Map);
    }
    return Error(res.data['message']);
  }

  static Future<LoadingState<void>> confirmRefresh(
    LoginAccount account, {
    required String session,
  }) async {
    final params = <String, dynamic>{
      'access_key': account.accessKey,
      'refresh_token': account.refresh,
      'mid': account.mid,
      'session': session,
    };
    AppSign.appSign(params, account.app);
    final res = await Request().post(
      Api.confirmRefresh,
      queryParameters: params,
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    }
    return Error(res.data['message']);
  }
}