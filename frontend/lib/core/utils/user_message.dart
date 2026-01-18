import 'package:flutter/foundation.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';

/// Locale-aware generic fallback message when no specific error is available.
String get kGenericErrorMessage => AppStrings.current.genericErrorMessage;

/// Safe user-facing error message for a failed API response.
String userMessage(ApiResponse res, {String? fallback}) {
  final status = res.statusCode ?? 0;
  final message = res.message.trim();
  debugPrint('[api] $status $message');

  if (status >= 400 &&
      status < 500 &&
      message.isNotEmpty &&
      !_looksTechnical(message)) {
    return AppStrings.translateServerMessage(message, ApiService.languageCode);
  }
  if (fallback != null && fallback.trim().isNotEmpty) {
    return AppStrings.translateServerMessage(fallback, ApiService.languageCode);
  }
  return kGenericErrorMessage;
}

const _technicalHints = [
  'sqlstate',
  'gorm.',
  'pq:',
  'syntaxerror',
  'typeerror',
  'referenceerror',
  'exception:',
  'socketexception',
  'handshakeexception',
  'formatexception',
  'clientexception',
  'httpexception',
  'nullpointer',
  'stack trace',
  '<!doctype',
  '<html',
  'econnrefused',
  'etimedout',
  'enotfound',
  'xmlhttprequest',
  'errno',
  'panic:',
];

bool _looksTechnical(String message) {
  final lower = message.toLowerCase();
  return _technicalHints.any(lower.contains);
}

/// Safe user-facing message for unexpected exceptions (timeout, offline, parse).
String errorMessage(Object error, {String? fallback}) {
  debugPrint('[error] $error');
  if (fallback != null && fallback.trim().isNotEmpty) {
    return AppStrings.translateServerMessage(fallback, ApiService.languageCode);
  }
  return kGenericErrorMessage;
}
