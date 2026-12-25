import 'dart:convert';
import 'package:dio/dio.dart';

import '../models/holding.dart';

/// 行情查询结果
class MarketQuote {
  final String name;
  final double latestPrice;
  final double prevClose;

  const MarketQuote({
    required this.name,
    required this.latestPrice,
    required this.prevClose,
  });
}

/// 行情服务异常
class MarketException implements Exception {
  final String message;
  const MarketException(this.message);

  @override
  String toString() => message;
}

/// 跨市场免费行情与汇率抓取服务
class MarketService {
  MarketService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 8),
                sendTimeout: const Duration(seconds: 8),
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
                  'Accept': 'application/json, text/plain, */*',
                },
              ),
            );

  final Dio _dio;

  /// 根据市场类型统一获取标的行情
  Future<MarketQuote> fetchQuote(MarketType market, String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      throw const MarketException('标的代码不能为空');
    }
    switch (market) {
      case MarketType.cnFund:
        return fetchCnFundQuote(trimmed);
      case MarketType.usStock:
        return fetchUsStockQuote(trimmed);
    }
  }

  /// 国内场外基金行情（天天基金移动端 API，失败时自动回退东方财富历史净值接口）
  Future<MarketQuote> fetchCnFundQuote(String code) async {
    try {
      final response = await _dio.get<dynamic>(
        'https://fundmobapi.eastmoney.com/FundMNewApi/FundMNFInfo',
        queryParameters: {
          'pageIndex': 1,
          'pageSize': 1,
          'appType': 'ttjj',
          'product': 'EFund',
          'plat': 'Android',
          'deviceid': '123456',
          'Version': 1,
          'Fcodes': code,
        },
        // 移动端接口若带桌面浏览器 User-Agent 会触发风控拦截，需覆盖为 okhttp UA
        options: Options(headers: const {'User-Agent': 'okhttp/4.12.0'}),
      );

      final dynamic rawData = response.data;
      final Map<String, dynamic> jsonMap = rawData is String
          ? jsonDecode(rawData) as Map<String, dynamic>
          : Map<String, dynamic>.from(rawData as Map);

      final datas = jsonMap['Datas'] as List?;
      if (datas != null && datas.isNotEmpty) {
        final item = Map<String, dynamic>.from(datas.first as Map);
        final name = (item['SHORTNAME'] as String?)?.trim() ?? code;
        final gsz = double.tryParse('${item['GSZ'] ?? ''}');
        final nav = double.tryParse('${item['NAV'] ?? ''}');
        final navChgrt = double.tryParse('${item['NAVCHGRT'] ?? ''}');

        final hasGsz = gsz != null && gsz > 0;
        final latestPrice = hasGsz ? gsz : (nav ?? 0.0);

        double prevClose = 0.0;
        if (hasGsz && nav != null && nav > 0) {
          prevClose = nav;
        } else if (nav != null && nav > 0 && navChgrt != null) {
          final denom = 1 + navChgrt / 100;
          if (denom > 0) {
            prevClose = nav / denom;
          }
        }

        if (latestPrice > 0) {
          return MarketQuote(
            name: name,
            latestPrice: latestPrice,
            prevClose: prevClose,
          );
        }
      }

      // 主接口未返回有效数据时回退到东方财富 f10/lsjz 接口
      return await _fetchCnFundFromLsjz(code);
    } on DioException catch (e) {
      try {
        return await _fetchCnFundFromLsjz(code);
      } catch (_) {
        throw MarketException(_formatDioError('基金 $code', e));
      }
    } catch (e) {
      if (e is MarketException) rethrow;
      throw MarketException('解析基金 $code 行情失败: $e');
    }
  }

  /// 兜底：东方财富历史净值接口
  Future<MarketQuote> _fetchCnFundFromLsjz(String code) async {
    final response = await _dio.get<dynamic>(
      'https://api.fund.eastmoney.com/f10/lsjz',
      queryParameters: {
        'fundCode': code,
        'pageIndex': 1,
        'pageSize': 2,
      },
      options: Options(
        headers: const {'Referer': 'https://fundf10.eastmoney.com/'},
      ),
    );

    final dynamic rawData = response.data;
    final Map<String, dynamic> jsonMap = rawData is String
        ? jsonDecode(rawData) as Map<String, dynamic>
        : Map<String, dynamic>.from(rawData as Map);

    final list = jsonMap['Data']?['LSJZList'] as List?;
    if (list == null || list.isEmpty) {
      throw MarketException('未找到基金 $code 的净值数据');
    }

    final latestItem = Map<String, dynamic>.from(list.first as Map);
    final latestPrice = double.tryParse('${latestItem['DWJZ'] ?? ''}') ?? 0.0;
    if (latestPrice <= 0) {
      throw MarketException('基金 $code 返回的净值无效');
    }

    double prevClose = 0.0;
    if (list.length > 1) {
      final prevItem = Map<String, dynamic>.from(list[1] as Map);
      prevClose = double.tryParse('${prevItem['DWJZ'] ?? ''}') ?? 0.0;
    }

    return MarketQuote(
      name: code,
      latestPrice: latestPrice,
      prevClose: prevClose,
    );
  }

  /// 美股 / ETF 行情（Yahoo Finance 优先，超时或拦截时自动回退腾讯美股接口）
  Future<MarketQuote> fetchUsStockQuote(String code) async {
    final symbol = code.toUpperCase();
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://query1.finance.yahoo.com/v8/finance/chart/$symbol',
        queryParameters: const {
          'interval': '1d',
          'range': '5d',
        },
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );

      final data = response.data;
      final results = data?['chart']?['result'] as List?;
      if (results != null && results.isNotEmpty) {
        final firstResult = results.first as Map<String, dynamic>;
        final meta = firstResult['meta'] as Map<String, dynamic>?;
        if (meta != null) {
          final latest = (meta['regularMarketPrice'] as num?)?.toDouble();
          double? prev = (meta['previousClose'] as num?)?.toDouble();

          // range=5d 时 chartPreviousClose 是 5 天前收盘价，不能优先当作昨收价
          if (prev == null || prev <= 0) {
            final closes =
                firstResult['indicators']?['quote']?[0]?['close'] as List?;
            if (closes != null) {
              final validCloses = closes
                  .whereType<num>()
                  .map((e) => e.toDouble())
                  .where((e) => e > 0)
                  .toList();
              if (validCloses.length >= 2) {
                prev = validCloses[validCloses.length - 2];
              }
            }
          }
          prev ??= (meta['chartPreviousClose'] as num?)?.toDouble();

          final name = (meta['shortName'] as String?) ??
              (meta['longName'] as String?) ??
              (meta['symbol'] as String?) ??
              symbol;

          if (latest != null && latest > 0) {
            return MarketQuote(
              name: name.trim(),
              latestPrice: latest,
              prevClose: prev ?? 0.0,
            );
          }
        }
      }

      return await _fetchUsStockFromTencent(symbol);
    } on DioException catch (e) {
      try {
        return await _fetchUsStockFromTencent(symbol);
      } catch (_) {
        throw MarketException(_formatDioError('美股 $symbol', e));
      }
    } catch (e) {
      if (e is MarketException) rethrow;
      try {
        return await _fetchUsStockFromTencent(symbol);
      } catch (_) {
        throw MarketException('解析美股 $symbol 行情失败: $e');
      }
    }
  }

  /// 兜底：腾讯美股直连接口（国内网络可用）
  Future<MarketQuote> _fetchUsStockFromTencent(String symbol) async {
    final response = await _dio.get<List<int>>(
      'https://qt.gtimg.cn/q=us$symbol',
      options: Options(responseType: ResponseType.bytes),
    );
    final raw = utf8.decode(response.data ?? const [], allowMalformed: true);
    final match = RegExp(r'="([^"]+)"').firstMatch(raw);
    if (match == null) {
      throw MarketException('未找到美股标的 $symbol');
    }

    final parts = match.group(1)!.split('~');
    if (parts.length < 5) {
      throw MarketException('未找到美股标的 $symbol');
    }

    final latest = double.tryParse(parts[3]) ?? 0.0;
    final prevClose = double.tryParse(parts[4]) ?? 0.0;
    if (latest <= 0) {
      throw MarketException('美股 $symbol 返回的价格无效');
    }

    // parts[46] 通常为英文全称（纯 ASCII，避免 GBK 字节解码乱码）
    final asciiName = parts.length > 46 ? parts[46].trim() : '';
    final name = asciiName.isNotEmpty ? asciiName : symbol;

    return MarketQuote(
      name: name,
      latestPrice: latest,
      prevClose: prevClose,
    );
  }

  /// 获取 USD/CNY 实时汇率（Yahoo 优先，失败自动回退腾讯外汇直连接口）
  Future<double> fetchUsdCnyRate() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://query1.finance.yahoo.com/v8/finance/chart/CNY=X',
        queryParameters: const {
          'interval': '1d',
          'range': '5d',
        },
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );

      final results = response.data?['chart']?['result'] as List?;
      if (results != null && results.isNotEmpty) {
        final meta = (results.first as Map<String, dynamic>)['meta']
            as Map<String, dynamic>?;
        final rate = (meta?['regularMarketPrice'] as num?)?.toDouble();
        if (rate != null && rate > 0) {
          return rate;
        }
      }
      return await _fetchUsdCnyFromTencent();
    } on DioException catch (e) {
      try {
        return await _fetchUsdCnyFromTencent();
      } catch (_) {
        throw MarketException(_formatDioError('USD/CNY 汇率', e));
      }
    } catch (e) {
      if (e is MarketException) rethrow;
      try {
        return await _fetchUsdCnyFromTencent();
      } catch (_) {
        throw MarketException('获取 USD/CNY 汇率失败: $e');
      }
    }
  }

  /// 兜底：腾讯外汇直连接口（whUSDCNY）
  Future<double> _fetchUsdCnyFromTencent() async {
    final response = await _dio.get<List<int>>(
      'https://qt.gtimg.cn/q=whUSDCNY',
      options: Options(responseType: ResponseType.bytes),
    );
    final raw = utf8.decode(response.data ?? const [], allowMalformed: true);
    final match = RegExp(r'="([^"]+)"').firstMatch(raw);
    if (match == null) {
      throw const MarketException('未获取到 USD/CNY 汇率');
    }
    final parts = match.group(1)!.split('~');
    final rate = parts.length > 3 ? double.tryParse(parts[3]) : null;
    if (rate == null || rate <= 0) {
      throw const MarketException('USD/CNY 汇率数值无效');
    }
    return rate;
  }

  String _formatDioError(String target, DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '获取$target超时，请检查网络连接';
      case DioExceptionType.connectionError:
        return '网络连接异常，无法获取$target';
      default:
        final code = e.response?.statusCode;
        return code != null
            ? '获取$target失败 (HTTP $code)'
            : '获取$target失败: ${e.message ?? '未知错误'}';
    }
  }
}
