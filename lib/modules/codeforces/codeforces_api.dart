import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Lightweight DTO for a Codeforces `user.status` submission entry.
class CfSubmissionDto {
  const CfSubmissionDto({
    required this.id,
    required this.problemKey,
    required this.verdict,
    required this.submittedAt,
    this.problemName = '',
    this.rating,
    this.tags = const <String>[],
  });

  final int id;
  final String problemKey;
  final String problemName;
  final String verdict;
  final DateTime submittedAt;
  final int? rating;
  final List<String> tags;

  factory CfSubmissionDto.fromJson(Map<String, Object?> json) {
    final problem = json['problem'] as Map<String, Object?>? ?? const {};
    final contestId = problem['contestId'] ?? json['contestId'];
    final index = problem['index'] as String? ?? '';
    final problemKey = contestId != null ? '$contestId$index' : index;
    final createdSeconds = (json['creationTimeSeconds'] as num?)?.toInt() ?? 0;
    final rawTags = problem['tags'] as List<Object?>? ?? const [];

    return CfSubmissionDto(
      id: (json['id'] as num).toInt(),
      problemKey: problemKey,
      problemName: problem['name'] as String? ?? '',
      verdict: json['verdict'] as String? ?? 'UNKNOWN',
      submittedAt: DateTime.fromMillisecondsSinceEpoch(
        createdSeconds * 1000,
        isUtc: true,
      ),
      rating: (problem['rating'] as num?)?.toInt(),
      tags: rawTags.whereType<String>().toList(growable: false),
    );
  }
}

/// Lightweight DTO for a Codeforces `contest.list` entry.
class CfContestDto {
  const CfContestDto({
    required this.id,
    required this.name,
    required this.phase,
    required this.durationSeconds,
    this.startTime,
  });

  final int id;
  final String name;
  final String phase;
  final int durationSeconds;
  final DateTime? startTime;

  factory CfContestDto.fromJson(Map<String, Object?> json) {
    final startSeconds = (json['startTimeSeconds'] as num?)?.toInt();
    return CfContestDto(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      phase: json['phase'] as String? ?? '',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      startTime: startSeconds != null
          ? DateTime.fromMillisecondsSinceEpoch(
              startSeconds * 1000,
              isUtc: true,
            )
          : null,
    );
  }
}

/// Public Codeforces REST API client backed by [Dio].
///
/// Calls `codeforces.com/api/` directly on native platforms and routes through
/// the Supabase `codeforces-proxy` Edge Function on web (CORS bypass).
class CodeforcesApi {
  CodeforcesApi({Dio? dio, String? webProxyUrl})
    : _webProxyUrl = webProxyUrl ?? defaultWebProxyUrl,
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );

  static const String _baseUrl = 'https://codeforces.com/api/';
  static const String defaultWebProxyUrl =
      'https://hrlcortxhwajzxlcquuh.supabase.co/functions/v1/codeforces-proxy';

  final Dio _dio;
  final String _webProxyUrl;

  Future<Response<Map<String, Object?>>> _getEndpoint(
    String endpoint,
    Map<String, Object> params,
  ) {
    if (kIsWeb) {
      return _dio.get<Map<String, Object?>>(
        _webProxyUrl,
        queryParameters: <String, Object>{'endpoint': endpoint, ...params},
      );
    }
    return _dio.get<Map<String, Object?>>(
      '$_baseUrl$endpoint',
      queryParameters: params,
    );
  }

  Future<({String? error, List<CfSubmissionDto> data})> fetchUserStatus({
    required String handle,
    int from = 1,
    int count = 200,
  }) async {
    final trimmed = handle.trim();
    if (trimmed.isEmpty) {
      return (
        error: 'Codeforces handle must not be empty.',
        data: const <CfSubmissionDto>[],
      );
    }

    try {
      final response = await _getEndpoint(
        'user.status',
        <String, Object>{
          'handle': trimmed,
          'from': from,
          'count': count,
        },
      );
      final parsed = _extractResultList(response.data);
      if (parsed.error != null) {
        return (error: parsed.error, data: const <CfSubmissionDto>[]);
      }

      final submissions = parsed.items
          .whereType<Map<String, Object?>>()
          .map(CfSubmissionDto.fromJson)
          .toList(growable: false);
      return (error: null, data: submissions);
    } on DioException catch (e) {
      return (
        error: e.message ?? 'Network error fetching Codeforces user.status.',
        data: const <CfSubmissionDto>[],
      );
    } catch (e) {
      return (
        error: 'Failed to parse Codeforces user.status: $e',
        data: const <CfSubmissionDto>[],
      );
    }
  }

  Future<({String? error, List<CfContestDto> data})> fetchContestList({
    bool gym = false,
  }) async {
    try {
      final response = await _getEndpoint(
        'contest.list',
        <String, Object>{'gym': gym},
      );
      final parsed = _extractResultList(response.data);
      if (parsed.error != null) {
        return (error: parsed.error, data: const <CfContestDto>[]);
      }

      final contests = parsed.items
          .whereType<Map<String, Object?>>()
          .map(CfContestDto.fromJson)
          .toList(growable: false);
      return (error: null, data: contests);
    } on DioException catch (e) {
      return (
        error: e.message ?? 'Network error fetching Codeforces contest.list.',
        data: const <CfContestDto>[],
      );
    } catch (e) {
      return (
        error: 'Failed to parse Codeforces contest.list: $e',
        data: const <CfContestDto>[],
      );
    }
  }

  ({String? error, List<Object?> items}) _extractResultList(
    Map<String, Object?>? body,
  ) {
    if (body == null) {
      return (error: 'Empty response from Codeforces API.', items: const []);
    }
    if (body['status'] != 'OK') {
      final comment = body['comment'] as String? ?? 'Codeforces API error.';
      return (error: comment, items: const []);
    }
    final result = body['result'];
    if (result is! List<Object?>) {
      return (
        error: 'Unexpected result payload from Codeforces API.',
        items: const [],
      );
    }
    return (error: null, items: result);
  }
}
