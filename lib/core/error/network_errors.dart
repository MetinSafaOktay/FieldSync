import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Whether [error] means "could not reach the server" rather than
/// "the server said no".
bool isNetworkError(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is HttpException ||
      error is HandshakeException) {
    return true;
  }
  if (error is AuthRetryableFetchException) return true;
  final text = error.toString();
  return text.contains('ClientException') ||
      text.contains('SocketException') ||
      text.contains('Connection refused') ||
      text.contains('Failed host lookup');
}
