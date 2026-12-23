import 'worker/protocol.dart';

// Connection state exposed to the UI by SessionController (phase-1 §6)
class SessionState {
  const SessionState({
    this.phase = ConnectionPhase.idle,
    this.profileId,
    this.profileName,
    this.url,
    this.connectingSince,
    this.connectedSince,
    this.attempt = 0,
    this.nextRetryAt,
    this.error,
    this.grantedTopics = const [],
    this.rejectedTopics = const [],
    this.messagesTotal = 0,
    this.topicCount = 0,
    this.messagesPerSecond = 0,
    this.coalescing = false,
    this.batchCount = 0,
    this.lastBatchSize = 0,
    this.reconnectCount = 0,
  });

  final ConnectionPhase phase;
  final String? profileId;
  final String? profileName;
  final String? url;
  final DateTime? connectingSince;
  final DateTime? connectedSince;

  // Reconnect attempt number and time of next attempt
  final int attempt;
  final DateTime? nextRetryAt;

  // Last failure, shown in the connection dialog
  final ErrorEvent? error;

  // Subscription results of the current connection
  final List<String> grantedTopics;
  final List<String> rejectedTopics;

  // Counters for the control screen and status bar
  final int messagesTotal;
  final int topicCount;
  final double messagesPerSecond;
  final bool coalescing;
  final int batchCount;
  final int lastBatchSize;
  final int reconnectCount;

  bool get isConnected => phase == ConnectionPhase.connected;
  bool get isBusy => phase == ConnectionPhase.connecting;

  // Session is alive (connected or trying to get back)
  bool get isActive {
    return phase == ConnectionPhase.connected || phase == ConnectionPhase.reconnecting;
  }

  SessionState copyWith({
    ConnectionPhase? phase,
    String? profileId,
    String? profileName,
    String? url,
    DateTime? connectingSince,
    DateTime? connectedSince,
    int? attempt,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    ErrorEvent? error,
    bool clearError = false,
    List<String>? grantedTopics,
    List<String>? rejectedTopics,
    int? messagesTotal,
    int? topicCount,
    double? messagesPerSecond,
    bool? coalescing,
    int? batchCount,
    int? lastBatchSize,
    int? reconnectCount,
  }) {
    var retryAt = nextRetryAt ?? this.nextRetryAt;
    if (clearNextRetryAt) {
      retryAt = null;
    }
    var err = error ?? this.error;
    if (clearError) {
      err = null;
    }
    return SessionState(
      phase: phase ?? this.phase,
      profileId: profileId ?? this.profileId,
      profileName: profileName ?? this.profileName,
      url: url ?? this.url,
      connectingSince: connectingSince ?? this.connectingSince,
      connectedSince: connectedSince ?? this.connectedSince,
      attempt: attempt ?? this.attempt,
      nextRetryAt: retryAt,
      error: err,
      grantedTopics: grantedTopics ?? this.grantedTopics,
      rejectedTopics: rejectedTopics ?? this.rejectedTopics,
      messagesTotal: messagesTotal ?? this.messagesTotal,
      topicCount: topicCount ?? this.topicCount,
      messagesPerSecond: messagesPerSecond ?? this.messagesPerSecond,
      coalescing: coalescing ?? this.coalescing,
      batchCount: batchCount ?? this.batchCount,
      lastBatchSize: lastBatchSize ?? this.lastBatchSize,
      reconnectCount: reconnectCount ?? this.reconnectCount,
    );
  }
}
