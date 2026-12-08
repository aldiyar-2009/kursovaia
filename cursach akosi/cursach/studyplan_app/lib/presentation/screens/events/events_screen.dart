import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../bloc/deadline/deadline_bloc.dart';
import '../../../bloc/deadline/deadline_event.dart';
import '../../../bloc/deadline/deadline_state.dart';
import '../../../bloc/events/events_bloc.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/deadline_model.dart';
import '../../../data/models/event_model.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';

/// Мероприятия АИТУ из DSVR News и других каналов: «Скоро» и «Прошедшие».
class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: BlocBuilder<EventsBloc, EventsState>(
        builder: (context, state) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Мероприятия'),
              actions: [
                IconButton(
                  tooltip: 'Обновить',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => context.read<EventsBloc>().add(const LoadEventsEvent()),
                ),
                const ProfileAction(),
              ],
              bottom: TabBar(
                tabs: [
                  Tab(text: 'Скоро (${state.upcoming.length})'),
                  const Tab(text: 'Прошедшие'),
                ],
              ),
            ),
            body: Column(
              children: [
                if (state.fromCache)
                  OfflineBanner(onRetry: () => context.read<EventsBloc>().add(const LoadEventsEvent())),
                Expanded(
                  child: state.status == EventsStatus.loading
                      ? const Center(child: CircularProgressIndicator())
                      : state.status == EventsStatus.error
                          ? EmptyStateView(
                              icon: Icons.cloud_off,
                              title: 'Не удалось загрузить мероприятия',
                              description: state.errorMessage ?? '',
                              buttonText: 'Повторить',
                              onButtonPressed: () => context.read<EventsBloc>().add(const LoadEventsEvent()),
                            )
                          : TabBarView(
                              children: [
                                _EventsList(events: state.upcoming, upcoming: true),
                                _EventsList(events: state.past, upcoming: false),
                              ],
                            ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EventsList extends StatelessWidget {
  final List<EventModel> events;
  final bool upcoming;

  const _EventsList({required this.events, required this.upcoming});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => context.read<EventsBloc>().add(const LoadEventsEvent()),
      child: events.isEmpty
          ? ListView(children: [
              const SizedBox(height: 60),
              EmptyStateView(
                icon: Icons.celebration_outlined,
                title: upcoming ? 'Скоро ничего не запланировано' : 'Прошедших мероприятий нет',
                description: 'Мероприятия автоматически появляются из канала DSVR News',
              ),
            ])
          : BlocBuilder<DeadlineBloc, DeadlineState>(
              buildWhen: (p, c) => p.addedEventIds != c.addedEventIds,
              builder: (context, deadlines) => ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 24),
                itemCount: events.length,
                itemBuilder: (context, i) => _EventCard(
                  event: events[i],
                  upcoming: upcoming,
                  inPlan: deadlines.addedEventIds.contains(events[i].id),
                ),
              ),
            ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final EventModel event;
  final bool upcoming;
  final bool inPlan;

  const _EventCard({required this.event, required this.upcoming, required this.inPlan});

  void _addToPlan(BuildContext context) {
    context.read<DeadlineBloc>().add(CreateDeadlineEvent(
          title: event.title,
          description: [
            if (event.place != null) '📍 ${event.place}',
            if (event.link != null) event.link!,
            if (event.postUrl != null) event.postUrl!,
          ].join('\n'),
          dueDate: event.planDate,
          priority: 2,
          category: DeadlineCategory.event,
          sourceEventId: event.id,
        ));
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(event.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            _MetaRow(event: event),
            const SizedBox(height: 14),
            SelectableText(event.text ?? '', style: const TextStyle(fontSize: 14, height: 1.4)),
            const SizedBox(height: 16),
            if (event.postUrl != null)
              OutlinedButton.icon(
                onPressed: () => openLink(context, event.postUrl),
                icon: const Icon(Icons.telegram),
                label: const Text('Открыть пост в Telegram'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = event.startsAt.toLocal();
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.dividerLight),
      ),
      child: InkWell(
        onTap: () => _showDetails(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Дата-плитка
              Container(
                width: 54,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: upcoming ? AppColors.primaryContainer : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      '${local.day}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: upcoming ? AppColors.primaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                    Text(
                      DateFormat('MMM', 'ru').format(local),
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondaryLight),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    _MetaRow(event: event),
                    if (upcoming) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (event.link != null)
                            TextButton(
                              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                              onPressed: () => openLink(context, event.link),
                              child: const Text('Регистрация'),
                            ),
                          const Spacer(),
                          inPlan
                              ? const Chip(
                                  avatar: Icon(Icons.check, size: 16, color: AppColors.statusCompleted),
                                  label: Text('В плане'),
                                  visualDensity: VisualDensity.compact,
                                )
                              : FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                                  onPressed: () => _addToPlan(context),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('В мой план'),
                                ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final EventModel event;
  const _MetaRow({required this.event});

  @override
  Widget build(BuildContext context) {
    final local = event.startsAt.toLocal();
    const style = TextStyle(fontSize: 12.5, color: AppColors.textSecondaryLight);
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.schedule, size: 14, color: AppColors.textSecondaryLight),
          const SizedBox(width: 4),
          Text(
            event.hasTime
                ? DateFormat('EEE, d MMM · HH:mm', 'ru').format(local)
                : DateFormat('EEE, d MMM', 'ru').format(local),
            style: style,
          ),
        ]),
        if (event.place != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.place_outlined, size: 14, color: AppColors.textSecondaryLight),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(event.place!, style: style, overflow: TextOverflow.ellipsis),
            ),
          ]),
      ],
    );
  }
}
