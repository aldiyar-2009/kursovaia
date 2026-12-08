import 'package:equatable/equatable.dart';

/// Мероприятие университета (пост из DSVR News и других каналов).
class EventModel extends Equatable {
  final int id;
  final String source;
  final String title;
  final String? text;
  final DateTime startsAt;
  final bool hasTime;
  final String? place;
  final String? link; // регистрация / билеты
  final String? imageUrl;
  final String? postUrl;

  const EventModel({
    required this.id,
    required this.source,
    required this.title,
    this.text,
    required this.startsAt,
    this.hasTime = false,
    this.place,
    this.link,
    this.imageUrl,
    this.postUrl,
  });

  factory EventModel.fromJson(Map<String, dynamic> j) => EventModel(
        id: (j['id'] as num).toInt(),
        source: (j['source'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        text: j['text'] as String?,
        startsAt: DateTime.parse(j['starts_at'] as String),
        hasTime: j['has_time'] == true,
        place: j['place'] as String?,
        link: j['link'] as String?,
        imageUrl: j['image_url'] as String?,
        postUrl: j['post_url'] as String?,
      );

  /// Время окончания для дедлайна в личном плане: само событие или конец дня.
  DateTime get planDate => hasTime
      ? startsAt
      : DateTime(startsAt.toLocal().year, startsAt.toLocal().month, startsAt.toLocal().day, 23, 59);

  @override
  List<Object?> get props => [id, source, title, startsAt, hasTime, place, link];
}
