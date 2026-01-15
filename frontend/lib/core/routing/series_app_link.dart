import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/reader/screens/reading_screen.dart';
import '../../features/reader/screens/series_detail_screen.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';

/// Web shares use the series slug and can use decimal episode numbers.
class SeriesAppLink extends StatefulWidget {
  const SeriesAppLink({super.key, required this.series, this.episode, this.panelUid});

  final String series;
  final String? episode;
  final String? panelUid;

  @override
  State<SeriesAppLink> createState() => _SeriesAppLinkState();
}

class _SeriesAppLinkState extends State<SeriesAppLink> {
  late Future<(int, int?)?> _destination;

  @override
  void initState() {
    super.initState();
    _destination = _resolve();
  }

  Future<(int, int?)?> _resolve() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      await auth.checkToken();
      if (!mounted) return null;
    }
    final series = Uri.encodeComponent(widget.series);
    final episode = widget.episode;
    final path = episode == null
        ? 'reader/series/$series'
        : 'reader/series/$series/episodes/${Uri.encodeComponent(episode)}';
    final result = await ApiService.get(path, forceRefresh: true);
    final data = result.payload;
    if (!result.success || data is! Map) return null;
    if (episode == null) {
      final id = int.tryParse('${data['id']}');
      return id == null || id <= 0 ? null : (id, null);
    }
    final item = data['episode'];
    if (item is! Map) return null;
    final seriesId = int.tryParse('${item['series_id']}');
    final episodeId = int.tryParse('${item['id']}');
    if (seriesId == null || seriesId <= 0 || episodeId == null || episodeId <= 0) {
      return null;
    }
    return (seriesId, episodeId);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _destination,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final destination = snapshot.data;
      if (destination == null) {
        final s = context.strings;
        return Scaffold(
          appBar: AppBar(title: Text(s.tr('Story link', 'Tautan cerita'))),
          body: Center(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.tr('Unable to open this story right now.', 'Cerita belum dapat dibuka.')),
              TextButton(
                onPressed: () => setState(() => _destination = _resolve()),
                child: Text(s.retry),
              ),
            ],
          )),
        );
      }
      final (seriesId, episodeId) = destination;
      return episodeId == null
          ? SeriesDetailScreen(seriesId: seriesId)
          : ReadingScreen(
              seriesId: seriesId,
              episodeId: episodeId,
              initialPanelUid: widget.panelUid,
            );
    },
  );
}
