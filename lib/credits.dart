import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

import 'package:material_ui/material_ui.dart';

const _surveyAsset = 'content/el/survey.json';

class CreditsPage extends StatefulWidget {
  const CreditsPage({super.key});

  @override
  State<CreditsPage> createState() => _CreditsPageState();
}

class _CreditsPageState extends State<CreditsPage> {
  AssetBundle? _bundle;
  late Future<List<_SurveySource>> _sources;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (_bundle == bundle) return;
    _bundle = bundle;
    _sources = _loadSources(bundle);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('credits-back'),
          tooltip: 'Επιστροφή',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Πηγές και Άδειες'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    color: theme.colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Heading(
                            'Περιεχόμενο Party Battle',
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Τα PB-original-01 και PB-original-02 περιέχουν '
                            'πρωτότυπες κάρτες Party Battle, με προσχέδια '
                            'που δημιουργήθηκαν με βοήθεια τεχνητής '
                            'νοημοσύνης. Οι κάρτες του Rank It και του '
                            'Popular Answer βασίζονται στις πηγές που '
                            'αναφέρονται παρακάτω.',
                            style: TextStyle(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Το σήμα, τα οκτώ σύμβολα παιχνιδιών και το κύπελλο '
                    'σχεδιάστηκαν για το Party Battle. Τα ηχητικά εφέ '
                    'δημιουργήθηκαν συνθετικά χωρίς μουσική ή ηχογραφημένα δείγματα.',
                  ),
                  const SizedBox(height: 20),
                  const _Heading('Whisper Small · whisper.cpp'),
                  const SizedBox(height: 8),
                  const Text(
                    'Αναγνώριση ομιλίας στη συσκευή. Πολυγλωσσικό μοντέλο OpenAI σε μορφή Q5_1, ανίχνευση ομιλίας Silero VAD 5.1.2 και βιβλιοθήκες whisper.cpp και ggml, με άδειες MIT.',
                  ),
                  TextButton(
                    onPressed: () async {
                      final notice = await rootBundle.loadString(
                        'native/WHISPER-LICENSES.txt',
                      );
                      if (!context.mounted) return;
                      await showDialog<void>(
                        context: context,
                        builder: (dialog) => AlertDialog(
                          title: const Text('Whisper και Silero · MIT'),
                          content: SingleChildScrollView(
                            child: SelectableText(notice),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: const Text('Κλείσιμο'),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Άδειες Whisper, Silero και ggml'),
                  ),
                  const SizedBox(height: 20),
                  const _Heading('Rank It'),
                  const SizedBox(height: 8),
                  const SelectableText(
                    'Οι τιμές προέρχονται από το Wikidata '
                    '(https://www.wikidata.org) και, για τα τρόφιμα, από το '
                    'USDA FoodData Central (https://fdc.nal.usda.gov). Και οι '
                    'δύο βάσεις διατίθενται με CC0 1.0 '
                    '(https://creativecommons.org/publicdomain/zero/1.0/). '
                    'Ελέγχθηκαν στις 2 Ιανουαρίου 2027. Η επιλογή, τα ελληνικά '
                    'κείμενα και οι στρογγυλοποιήσεις έγιναν για το Party Battle.',
                  ),
                  const SizedBox(height: 20),
                  const _Heading('Popular Answer'),
                  const SizedBox(height: 8),
                  const Text(
                    'Οι μετρήσεις προέρχονται από πραγματικές ιστορικές '
                    'έρευνες και αφορούν τους συμμετέχοντες στις έρευνες. '
                    'Δεν αποτελούν αντιπροσωπευτικό δείγμα της Ελλάδας. '
                    'Η χρήση των δεδομένων δεν συνεπάγεται έγκριση του '
                    'Party Battle από τους δημιουργούς των πηγών.',
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<List<_SurveySource>>(
                    future: _sources,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Semantics(
                          liveRegion: true,
                          child: const Text(
                            'Οι πηγές της έρευνας δεν είναι διαθέσιμες.',
                          ),
                        );
                      }
                      final sources = snapshot.data;
                      if (sources == null) {
                        return const Center(
                          child: CircularProgressIndicator(
                            semanticsLabel: 'Φόρτωση πηγών',
                          ),
                        );
                      }
                      if (sources.isEmpty) {
                        return const Text(
                          'Δεν έχουν καταχωριστεί πηγές έρευνας.',
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final source in sources) _SourceCard(source),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: () => showLicensePage(
                      context: context,
                      applicationName: 'Party Battle',
                    ),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Άδειες λογισμικού'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.color});

  final String title;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color),
    ),
  );
}

class _SourceCard extends StatelessWidget {
  const _SourceCard(this.source);

  final _SurveySource source;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: SelectableText(source.title, style: textTheme.titleMedium),
            ),
            for (final (label, value) in [
              ('Δημιουργός', source.author),
              ('Σύνδεσμος πηγής', source.url),
              ('Άδεια', source.license),
              ('Σύνδεσμος άδειας', source.licenseUrl),
              ('Τροποποιήσεις', source.changes),
            ]) ...[
              const SizedBox(height: 12),
              Text(label, style: textTheme.labelLarge),
              SelectableText(value),
            ],
          ],
        ),
      ),
    );
  }
}

Future<List<_SurveySource>> _loadSources(AssetBundle bundle) async {
  final document = jsonDecode(await bundle.loadString(_surveyAsset));
  if (document is! Map<String, dynamic> || document['sources'] is! List) {
    throw const FormatException('Missing survey sources');
  }
  return (document['sources'] as List).map(_SurveySource.fromJson).toList();
}

class _SurveySource {
  const _SurveySource({
    required this.title,
    required this.url,
    required this.author,
    required this.license,
    required this.licenseUrl,
    required this.changes,
  });

  factory _SurveySource.fromJson(Object? entry) {
    if (entry is! Map<String, dynamic>) {
      throw const FormatException('Invalid survey source');
    }

    String field(String key) {
      final value = entry[key];
      if (value is! String) {
        throw FormatException('Invalid survey source field: $key');
      }
      return value;
    }

    return _SurveySource(
      title: field('title'),
      url: field('url'),
      author: field('author'),
      license: field('license'),
      licenseUrl: field('licenseUrl'),
      changes: field('changes'),
    );
  }

  final String title;
  final String url;
  final String author;
  final String license;
  final String licenseUrl;
  final String changes;
}
