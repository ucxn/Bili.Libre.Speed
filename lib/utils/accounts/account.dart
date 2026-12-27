import 'package:PiliBro/common/constants.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/http/refresh.dart';
import 'package:PiliBro/models/common/account_type.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/accounts/grpc_headers.dart';
import 'package:PiliBro/utils/bili_device.dart';
import 'package:PiliBro/utils/id_utils.dart';
import 'package:PiliBro/utils/login_utils.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:hive_ce/hive.dart';

sealed class Account {
  Map<String, dynamic>? toJson() => null;

  Future<void>? onChange() => null;

  Set<AccountType> get type => const {};

  bool get activated => false;

  set activated(bool value) => throw UnimplementedError();

  String? get accessKey => throw UnimplementedError();

  DefaultCookieJar get cookieJar => throw UnimplementedError();

  String get csrf => throw UnimplementedError();

  Future<void> delete() => throw UnimplementedError();

  Map<String, String> get headers => throw UnimplementedError();

  Map<String, String> get grpcHeaders => throw UnimplementedError();

  Map<String, String> get replyGrpcHeaders => throw UnimplementedError();

  bool get isLogin => throw UnimplementedError();

  int get mid => throw UnimplementedError();

  String? get refresh => throw UnimplementedError();

  /// 签名与自报身份所用的客户端，跟着 access_key 的来历走
  BiliApp get app => BiliApp.phone;

  /// App 端 REST 请求的公共请求头
  Map<String, String> get appHeaders => throw UnimplementedError();

  int? get expiresIn => null;

  const Account();
}

@HiveType(typeId: 9)
class LoginAccount extends Account {
  @override
  final bool isLogin = true;
  @override
  @HiveField(0)
  final DefaultCookieJar cookieJar;
  String? _accessKey;
  @override
  @HiveField(1)
  String? get accessKey => _accessKey;
  String? _refresh;
  @override
  @HiveField(2)
  String? get refresh => _refresh;
  @override
  @HiveField(3)
  final Set<AccountType> type;

  /// 短信、密码登录拿到的是粉版 token；扫码只能走电视接口，拿到的是 HD token
  @HiveField(4)
  final bool phone;

  /// 短信、密码登录的账号另用 cookie 换来的 HD token，勾选平板推荐时才换
  @HiveField(5)
  String? hdAccessKey;

  @HiveField(6)
  int? _expiresIn;
  @override
  int? get expiresIn => _expiresIn;

  /// 某一端的 token：主 token 归它来历的那一端，HD 另有换来的一份
  String? tokenOf(BiliApp app) => app == this.app
      ? accessKey
      : app == BiliApp.hd
      ? hdAccessKey
      : null;

  @override
  BiliApp get app => phone ? BiliApp.phone : BiliApp.hd;

  @override
  bool activated = false;

  @override
  late final int mid = int.parse(_midStr);

  @override
  late final Map<String, String> headers = {
    ...Constants.baseHeaders,
    'app-key': app.keyName,
    'x-bili-mid': _midStr,
    'x-bili-aurora-eid': IdUtils.genAuroraEid(mid),
  };

  @override
  late final Map<String, String> appHeaders = BiliDevice.appHeaders(app, mid);

  Map<String, String>? _grpcHeaders;

  @override
  Map<String, String> get grpcHeaders =>
      _grpcHeaders ??= GrpcHeaders.newHeaders(app, mid, accessKey);

  Map<String, String>? _replyGrpcHeaders;

  @override
  Map<String, String> get replyGrpcHeaders => _replyGrpcHeaders ??=
      GrpcHeaders.replyHeaders(tokenOf(BiliApp.hd) ?? accessKey);

  String? _csrf;

  @override
  String get csrf => _csrf ??=
      cookieJar.domainCookies['bilibili.com']!['/']!['bili_jct']!.cookie.value;

  bool _hasDelete = false;

  @override
  Future<void> delete() {
    _hasDelete = true;
    return Future.wait([cookieJar.deleteAll(), _box.delete(_midStr)]);
  }

  @override
  Future<void>? onChange() {
    _grpcHeaders = null;
    _replyGrpcHeaders = null; // 换来 HD token 或刷新 token 后请求头要跟着换
    _csrf = null;
    if (_hasDelete) return null;
    return _box.put(_midStr, this);
  }

  @override
  Map<String, dynamic>? toJson() => {
    'cookies': cookieJar.toJson(),
    'accessKey': accessKey,
    'refresh': refresh,
    'type': type.map((i) => i.index).toList(),
    'phone': phone,
    'hdAccessKey': hdAccessKey,
    'expires_in': ?expiresIn,
  };

  late final String _midStr = cookieJar
      .domainCookies['bilibili.com']!['/']!['DedeUserID']!
      .cookie
      .value;

  late final Box<LoginAccount> _box = Accounts.account;

  LoginAccount(
    this.cookieJar,
    this._accessKey,
    this._refresh, {
    Set<AccountType>? type,
    this.phone = false,
    this.hdAccessKey,
    int? expiresIn,
  }) : type = type ?? {},
       _expiresIn = expiresIn {
    cookieJar.setBuvid3();
  }

  factory LoginAccount.fromJson(Map json) => LoginAccount(
    BiliCookieJar.fromJson(json['cookies']),
    json['accessKey'],
    json['refresh'],
    type: (json['type'] as Iterable?)
        ?.map((i) => AccountType.values[i])
        .toSet(),
    phone: json['phone'] ?? false,
    hdAccessKey: json['hdAccessKey'],
    expiresIn: json['expires_in'],
  );

  // 2^21 秒 = 2,097,152 秒 ≈ 24.27 天；180 天有效期下约第 155.7 天刷新
  static const int _refreshAheadSeconds = 1 << 21;

  static int get _nowInSeconds => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  Future<void> refreshTokenIfNeeded() async {
    if (_accessKey == null || _refresh == null) return;
    try {
      var expiresIn = _expiresIn;
      if (expiresIn == null) {
        final oauthInfo = await RefreshHttp.oauthInfo(this);
        if (oauthInfo case Success(:final response)) {
          _expiresIn = expiresIn =
              _nowInSeconds + (response['expires_in'] as int);
          await onChange();
        }
      }
      if (expiresIn == null) return;
      if (expiresIn - _nowInSeconds >= _refreshAheadSeconds) return;

      final refreshToken = await RefreshHttp.refreshToken(this);
      if (refreshToken case Success(:final response)) {
        if (response['status'] != 0) return;

        final cookieInfo = response['cookie_info'] as Map;
        final cookies = cookieInfo['cookies'] as List;
        final sessdata =
            cookies.firstWhere((e) => e['name'] == 'SESSDATA')['value']
                as String;

        final confirm = await RefreshHttp.confirmRefresh(
          this,
          session: sessdata,
        );
        if (confirm.isSuccess) {
          final nowInSeconds = _nowInSeconds;
          final tokenInfo = response['token_info'] as Map;
          _accessKey = tokenInfo['access_token'] as String;
          _refresh = tokenInfo['refresh_token'] as String;
          _expiresIn = nowInSeconds + (tokenInfo['expires_in'] as int);

          final domainCookies = (cookieJar.domainCookies['bilibili.com'] ??= {
            '/': {},
          })['/']!;

          void onSaveCookie(String key, String value) {
            domainCookies[key] = SerializableCookie(
              Cookie(key, value)..setBiliDomain(),
            );
          }

          onSaveCookie('SESSDATA', sessdata);
          for (final cookie in cookies) {
            final value = cookie['value'];
            switch (cookie['name']) {
              case 'bili_jct':
                onSaveCookie('bili_jct', value);
              case 'DedeUserID':
                onSaveCookie('DedeUserID', value);
              case 'DedeUserID__ckMd5':
                onSaveCookie('DedeUserID__ckMd5', value);
              case 'sid':
                onSaveCookie('sid', value);
            }
          }
          onSaveCookie('b_nut', nowInSeconds.toString());

          await onChange();

          if (type.contains(AccountType.main)) {
            await LoginUtils.setWebCookie(this);
          }
        }
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }

  @override
  int get hashCode => mid.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LoginAccount && mid == other.mid);
}

class AnonymousAccount extends Account {
  @override
  final bool isLogin = false;
  @override
  final DefaultCookieJar cookieJar = DefaultCookieJar()..setBuvid3();
  @override
  final String? accessKey = null;
  @override
  final String? refresh = null;
  @override
  final Set<AccountType> type = {};
  @override
  final int mid = 0;
  @override
  final String csrf = '';
  @override
  final Map<String, String> headers = Constants.baseHeaders;

  @override
  late final Map<String, String> appHeaders = BiliDevice.appHeaders(
    BiliApp.phone,
    0,
  );

  @override
  late final Map<String, String> grpcHeaders = GrpcHeaders.newHeaders(
    BiliApp.phone,
    0,
  );

  @override
  late final Map<String, String> replyGrpcHeaders = GrpcHeaders.replyHeaders(
    null,
  );

  @override
  bool activated = false;

  @override
  Future<void> delete() =>
      cookieJar.deleteAll().whenComplete(cookieJar.setBuvid3);

  static final _instance = AnonymousAccount._();

  AnonymousAccount._();

  factory AnonymousAccount() => _instance;

  @override
  int get hashCode => cookieJar.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnonymousAccount && cookieJar == other.cookieJar);
}

extension BiliCookie on Cookie {
  void setBiliDomain([String domain = '.bilibili.com']) {
    this.domain = domain;
    httpOnly = false;
    path = '/';
  }
}

extension BiliCookieJar on DefaultCookieJar {
  Map<String, String> toJson() {
    final cookies = domainCookies['bilibili.com']?['/'] ?? const {};
    return {for (final i in cookies.values) i.cookie.name: i.cookie.value};
  }

  List<Cookie> toList() =>
      domainCookies['bilibili.com']?['/']?.entries
          .map((i) => i.value.cookie)
          .toList() ??
      [];

  void setBuvid3() {
    (domainCookies['bilibili.com'] ??= {
      '/': {},
    })['/']!['buvid3'] ??= SerializableCookie(
      Cookie('buvid3', IdUtils.genBuvid3())..setBiliDomain(),
    );
  }

  static DefaultCookieJar fromJson(Map json) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in json.entries)
              i.key: SerializableCookie(
                Cookie(i.key, i.value)..setBiliDomain(),
              ),
          },
        };

  static DefaultCookieJar fromList(List cookies) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in cookies)
              i['name']!: SerializableCookie(
                Cookie(i['name']!, i['value']!)..setBiliDomain(),
              ),
          },
        };
}

final class NoAccount extends Account {
  const NoAccount();
}