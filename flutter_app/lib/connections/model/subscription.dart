// One topic subscription of a connection profile
class Subscription {
  const Subscription({required this.topic, this.qos = 0});

  final String topic;
  final int qos;

  Subscription copyWith({String? topic, int? qos}) {
    return Subscription(topic: topic ?? this.topic, qos: qos ?? this.qos);
  }

  Map<String, dynamic> toJson() => {'topic': topic, 'qos': qos};

  factory Subscription.fromJson(Map<String, dynamic> json) {
    return Subscription(
      topic: json['topic'] as String? ?? '',
      qos: json['qos'] as int? ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is Subscription && other.topic == topic && other.qos == qos;
  }

  @override
  int get hashCode => Object.hash(topic, qos);
}
