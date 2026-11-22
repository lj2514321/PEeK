/// Result returned when initiating a Quick Connect authorization session.
class QuickConnectInitResult {
  const QuickConnectInitResult({required this.code, required this.secret});

  factory QuickConnectInitResult.fromJson(Map<String, dynamic> json) {
    return QuickConnectInitResult(
      code: json['Code']?.toString() ?? '',
      secret: json['Secret']?.toString() ?? '',
    );
  }

  final String code;
  final String secret;
}

/// Polling state returned while waiting for Quick Connect approval.
class QuickConnectStateResult {
  const QuickConnectStateResult({
    required this.authenticated,
    this.accessToken,
    this.userId,
    this.userName,
  });

  factory QuickConnectStateResult.fromJson(Map<String, dynamic> json) {
    final auth = json['Authenticated'] == true;
    final result = json['AuthenticationResult'];
    final user = result is Map ? result['User'] : null;
    return QuickConnectStateResult(
      authenticated: auth,
      accessToken: result is Map ? result['AccessToken']?.toString() : null,
      userId: user is Map ? user['Id']?.toString() : null,
      userName: user is Map ? user['Name']?.toString() : null,
    );
  }

  final bool authenticated;
  final String? accessToken;
  final String? userId;
  final String? userName;
}

/// Gateway contract for the Jellyfin/Emby Quick Connect authentication protocol.
abstract interface class QuickConnectClient {
  Future<QuickConnectInitResult?> initiateQuickConnect(Uri serverUri);

  Future<QuickConnectStateResult?> checkQuickConnectState(
    Uri serverUri,
    String secret,
  );
}
