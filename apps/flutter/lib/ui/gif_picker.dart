import 'dart:async';

import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Search + grid of GIFs (still frames). Tapping one calls [onPick] with the GIF URL.
class GifPicker extends StatefulWidget {
  const GifPicker({super.key, required this.controller, required this.onPick});
  final AppController controller;
  final ValueChanged<String> onPick;

  @override
  State<GifPicker> createState() => _GifPickerState();
}

class _GifPickerState extends State<GifPicker> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<GifResult> _gifs = const [];
  int? _next;
  bool _loading = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load(reset: true));
  }

  Future<void> _load({required bool reset}) async {
    final generation = reset ? ++_generation : _generation;
    final offset = reset ? 0 : (_next ?? 0);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.controller.gifs(_query.text.trim(), offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        if (reset) {
          _gifs = page.gifs;
        } else {
          final known = _gifs.map((g) => g.id).toSet();
          _gifs = [..._gifs, ...page.gifs.where((g) => !known.contains(g.id))];
        }
        _next = page.next;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        if (reset) _gifs = const [];
        _next = null;
        _error = e.code;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return Container(
      height: 300,
      color: c.glass,
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          GlassField(controller: _query, label: s.t('searchGifs'), onSubmitted: (_) => _load(reset: true)),
          const SizedBox(height: 6),
          Expanded(
            child: _error != null
                ? Center(child: Text(s.error(_error!), style: TextStyle(color: c.danger)))
                : GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                    ),
                    itemCount: _gifs.length + (_next != null || _loading ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i >= _gifs.length) {
                        return Center(
                          child: _loading
                              ? CircularProgressIndicator(color: c.accent, strokeWidth: 2)
                              : TextButton(
                                  onPressed: () => _load(reset: false),
                                  child: Text(s.t('loadMore'), style: TextStyle(color: c.accent)),
                                ),
                        );
                      }
                      final gif = _gifs[i];
                      return GestureDetector(
                        onTap: () => widget.onPick(gif.url),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            color: c.glassStrong,
                            child: netImage(gif.still),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
