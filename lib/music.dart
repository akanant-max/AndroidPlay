import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'models.dart';
import 'platform.dart';
import 'store.dart';
import 'thumbs.dart';
import 'widgets.dart';

/// Albums = the folders your music sits in.
Map<String, List<Item>> musicAlbums() {
  final m = <String, List<Item>>{};
  for (final i in store.music) {
    m.putIfAbsent(p.dirname(i.path), () => []).add(i);
  }
  for (final l in m.values) {
    l.sort((a, b) => naturalCompare(p.basename(a.path), p.basename(b.path)));
  }
  return m;
}

String _albumName(String dir) => p.basename(dir).isEmpty ? dir : p.basename(dir);

Widget _cover(Item first, {double size = 48}) {
  final art = thumbs.artFor(first);
  return ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: SizedBox(
      width: size,
      height: size,
      child: art == null
          ? Container(
              color: const Color(0xFF1A1A22),
              child: Icon(Icons.music_note, color: Colors.white38, size: size * 0.5),
            )
          : Image.file(File(art), fit: BoxFit.cover, cacheWidth: 300, gaplessPlayback: true),
    ),
  );
}

void _playShuffled(BuildContext c, List<Item> list) {
  if (list.isEmpty) return;
  final l = List.of(list)..shuffle(Random());
  playItems(c, l, 0);
}

class MusicPage extends StatefulWidget {
  const MusicPage({super.key});
  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  String q = '';
  bool searching = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, thumbs]),
      builder: (context, _) {
        final albums = musicAlbums();
        final keys = albums.keys.toList()..sort((a, b) => naturalCompare(_albumName(a), _albumName(b)));
        final all = [for (final k in keys) ...albums[k]!];
        final words = q.toLowerCase().split(' ').where((w) => w.isNotEmpty).toList();
        final hits = words.isEmpty
            ? <Item>[]
            : all.where((i) {
                final t = '${i.title} ${_albumName(p.dirname(i.path))}'.toLowerCase();
                return words.every(t.contains);
              }).toList();
        return Scaffold(
          appBar: AppBar(
            title: searching
                ? TextField(
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Search songs and albums', border: InputBorder.none),
                    onChanged: (v) => setState(() => q = v.trim()),
                  )
                : Text('Music (${all.length})'),
            actions: [
              IconButton(
                icon: Icon(searching ? Icons.close : Icons.search),
                onPressed: () => setState(() {
                  searching = !searching;
                  if (!searching) q = '';
                }),
              ),
              if (all.isNotEmpty)
                IconButton(
                  tooltip: 'Shuffle all',
                  icon: const Icon(Icons.shuffle),
                  onPressed: () => _playShuffled(context, all),
                ),
            ],
          ),
          body: all.isEmpty
              ? const EmptyState(Icons.library_music_outlined,
                  'No music yet. Add a folder with songs in the Sources tab.')
              : words.isNotEmpty
                  ? ListView(children: [for (var i = 0; i < hits.length; i++) TrackRow(hits, i)])
                  : LayoutBuilder(builder: (context, c) {
                      final cols = (c.maxWidth / 170).floor().clamp(2, 8);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.78,
                        ),
                        itemCount: keys.length,
                        itemBuilder: (_, i) {
                          final d = keys[i];
                          final tracks = albums[d]!;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => AlbumPage(dir: d))),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: LayoutBuilder(
                                    builder: (_, b) => _cover(tracks.first, size: b.maxWidth)),
                              ),
                              const SizedBox(height: 6),
                              Text(_albumName(d),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                              Text('${tracks.length} song${tracks.length == 1 ? '' : 's'}',
                                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            ]),
                          );
                        },
                      );
                    }),
        );
      },
    );
  }
}

class AlbumPage extends StatelessWidget {
  final String dir;
  const AlbumPage({super.key, required this.dir});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, thumbs]),
      builder: (context, _) {
        final tracks = musicAlbums()[dir] ?? <Item>[];
        var total = 0;
        for (final t in tracks) {
          total += store.durOf(t.path) ?? 0;
        }
        return Scaffold(
          appBar: AppBar(title: Text(_albumName(dir))),
          body: tracks.isEmpty
              ? const EmptyState(Icons.library_music_outlined, 'No songs here.')
              : ListView(padding: const EdgeInsets.only(bottom: 32), children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      _cover(tracks.first, size: 110),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_albumName(dir),
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            '${tracks.length} songs${total > 0 ? ' · ${fmt(Duration(milliseconds: total))}' : ''}',
                            style: const TextStyle(color: Colors.white60),
                          ),
                          Text(prettyPath(dir),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white38, fontSize: 12)),
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, children: [
                            FilledButton.icon(
                              onPressed: () => playItems(context, tracks, 0),
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Play'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _playShuffled(context, tracks),
                              icon: const Icon(Icons.shuffle),
                              label: const Text('Shuffle'),
                            ),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                  for (var i = 0; i < tracks.length; i++) TrackRow(tracks, i),
                ]),
        );
      },
    );
  }
}

/// One song in a list: number, title, length, ⋮.
class TrackRow extends StatelessWidget {
  final List<Item> list;
  final int index;
  const TrackRow(this.list, this.index, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = list[index];
    final d = store.durOf(t.path);
    return ListTile(
      dense: true,
      leading: SizedBox(
        width: 28,
        child: Text('${index + 1}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
      ),
      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(_albumName(p.dirname(t.path)),
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white38)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (d != null) Text(fmt(Duration(milliseconds: d)), style: const TextStyle(color: Colors.white60)),
        optionsButton(context, t),
      ]),
      onTap: () => playItems(context, list, index),
      onLongPress: isDesktop ? null : () => itemSheet(context, t),
    );
  }
}
