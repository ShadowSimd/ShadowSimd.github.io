// Builds the website: every page in every language, from one layout.
//
//   dart tool/build.dart            writes the pages and sitemap.xml
//   dart tool/build.dart --check    only says whether they are up to date
//
// See README.md for what goes where. No packages needed.

import 'dart:convert';
import 'dart:io';

typedef Json = Map<String, dynamic>;

/// The pages, in menu order, with their folder and their section of the text
/// files.
const pages = {
  'home': (folder: '', section: 'home'),
  'planets': (folder: 'planets/', section: 'planets'),
  'patch-notes': (folder: 'patch-notes/', section: 'patchNotes'),
  'socials': (folder: 'socials/', section: 'socials'),
  'privacy': (folder: 'privacy/', section: 'privacy'),
};

final root = File.fromUri(Platform.script).parent.parent.path;
final site = readJson('src/site.json');
final baseUrl = site['baseUrl'] as String;
final languages = (site['languages'] as List).cast<String>();
final defaultLanguage = site['defaultLanguage'] as String;
final problems = <String>[];

String read(String path) =>
    File('$root/$path').readAsStringSync().replaceAll('\r\n', '\n');
Json readJson(String path) => jsonDecode(read(path)) as Json;

void main(List<String> arguments) {
  final texts = {
    for (final language in languages)
      language: readJson('src/text/$language.json'),
  };
  for (final language in languages) {
    if (language == defaultLanguage) continue;
    compareKeys(texts[defaultLanguage], texts[language], language);
  }
  stopOnProblems();

  final output = <String, String>{
    for (final MapEntry(key: language, value: text) in texts.entries)
      for (final page in pages.keys)
        if (hasPage(page, language))
          '${path(page, language).substring(1)}index.html': buildPage(
            page,
            language,
            text,
            texts,
          ),
  };
  output['sitemap.xml'] = buildSitemap();
  for (final MapEntry(key: file, value: html) in output.entries) {
    checkPage(file, html, output);
  }
  stopOnProblems();

  var changed = 0;
  for (final MapEntry(key: name, value: html) in output.entries) {
    final file = File('$root/$name');
    if (file.existsSync() && read(name) == html) continue;
    changed++;
    print('${arguments.contains('--check') ? 'out of date' : 'wrote'}: $name');
    if (arguments.contains('--check')) continue;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(html);
  }
  print('${output.length} files, $changed changed.');
  if (arguments.contains('--check') && changed > 0) exitCode = 1;
}

void stopOnProblems() {
  if (problems.isEmpty) return;
  problems.forEach(stderr.writeln);
  exit(1);
}

// ---- Languages and addresses ---------------------------------------------

/// The privacy policy only exists in the languages it was written in.
bool hasPage(String page, String language) =>
    page != 'privacy' || File('$root/src/privacy/$language.html').existsSync();

/// English stays at the root, other languages go in their own folder, except
/// the privacy policy: the game links to /privacy/ and /privacy/fr/, so those
/// addresses must never change.
String path(String page, String language) {
  final folder = pages[page]!.folder;
  if (!hasPage(page, language)) return path(page, defaultLanguage);
  if (language == defaultLanguage) return '/$folder';
  return page == 'privacy' ? '/$folder$language/' : '/$language/$folder';
}

/// Every text of [reference] must exist in [other], with the same
/// `{placeholders}`.
void compareKeys(dynamic reference, dynamic other, String where) {
  if (reference is Map && other is Map) {
    for (final key in reference.keys) {
      if (other.containsKey(key)) {
        compareKeys(reference[key], other[key], '$where.$key');
      } else {
        problems.add('Missing text: $where.$key');
      }
    }
    for (final key in other.keys) {
      if (!reference.containsKey(key)) problems.add('Unknown: $where.$key');
    }
  } else if (reference is List && other is List) {
    if (reference.length != other.length) {
      problems.add('$where: ${other.length} texts, not ${reference.length}');
      return;
    }
    for (var i = 0; i < reference.length; i++) {
      compareKeys(reference[i], other[i], '$where[$i]');
    }
  } else if (reference is String && other is String) {
    if (where.contains('.language.')) return;
    final wanted = placeholders(reference), found = placeholders(other);
    if (!wanted.containsAll(found) || !found.containsAll(wanted)) {
      problems.add('$where: placeholders $found, not $wanted');
    }
  } else {
    problems.add('$where: not the same kind of text');
  }
}

Set<String> placeholders(String text) => {
  for (final match in RegExp(r'\{(\w+)\}').allMatches(text)) match[1]!,
};

/// [text] with the known `{placeholders}` filled in.
String fill(String text, Map<String, Object> values) => text.replaceAllMapped(
  RegExp(r'\{(\w+)\}'),
  (match) => '${values[match[1]] ?? match[0]}',
);

dynamic fillAll(dynamic text, Map<String, Object> values) => switch (text) {
  final String text => fill(text, values),
  final List<dynamic> list => [for (final item in list) fillAll(item, values)],
  final Map<dynamic, dynamic> map => <String, dynamic>{
    for (final MapEntry(:key, :value) in map.entries)
      key as String: fillAll(value, values),
  },
  _ => text,
};

String formatNumber(int number, Json language) => '$number'.replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+$)'),
  (_) => language['thousands'] as String,
);

/// "2026-12-24" or "2026-12" (day unknown) as the language writes it.
String formatDate(String date, Json language) {
  final parts = date.split('-').map(int.parse).toList();
  final text = fill(
    language[parts.length == 3 ? 'date' : 'monthOnly'] as String,
    {
      'year': parts[0],
      'month': (language['months'] as List)[parts[1] - 1] as String,
      if (parts.length == 3) 'day': parts[2],
    },
  );
  return text[0].toUpperCase() + text.substring(1);
}

// ---- Pages -----------------------------------------------------------------

String buildPage(
  String page,
  String code,
  Json rawText,
  Map<String, Json> all,
) {
  final language = rawText['language'] as Json;
  final systems = (site['systems'] as List).cast<Json>();
  final cells = (site['cells'] as List).cast<int>();
  final links = (site['links'] as Json).cast<String, String>();
  final planetCount = [for (final s in systems) ...s['planets'] as List].length;
  final text = fillAll(rawText, {
    'planetCount': planetCount,
    'systemCount': systems.length,
    'skillCount': site['skillCount'] as int,
    'challengeCount': site['challengeCount'] as int,
    'tierCount': site['tierCount'] as int,
    'cellsMin': formatNumber(cells.first, language),
    'cellsMax': formatNumber(cells.last, language),
    'planets': path('planets', code),
    'privacy': path('privacy', code),
    'discord': links['discord']!,
    'youtube': links['youtube']!,
  }) as Json;
  final common = text['common'] as Json;
  final section = text[pages[page]!.section] as Json;
  final url = '$baseUrl${path(page, code)}';
  const labels = {
    'home': 'home',
    'planets': 'planets',
    'patch-notes': 'patchNotes',
    'socials': 'socials',
    'privacy': 'privacy',
  };
  List<Json> menu(Iterable<String> entries) => [
    for (final entry in entries)
      {
        'url': path(entry, code),
        'label': common[labels[entry]],
        'current': entry == page ? ' aria-current="page"' : '',
      },
  ];
  final translated = [
    for (final other in languages)
      if (hasPage(page, other)) other,
  ];

  final data = <String, dynamic>{
    'title': section['title'],
    'description': section['description'],
    'shareTitle': section['shareTitle'],
    'shareDescription': section['shareDescription'],
    'url': url,
    'alternates': [
      for (final other in translated)
        {'code': other, 'url': '$baseUrl${path(page, other)}'},
      {'code': 'x-default', 'url': '$baseUrl${path(page, defaultLanguage)}'},
    ],
    'otherLanguages': [
      for (final other in languages)
        if (other != code)
          {
            'code': other,
            'url': path(page, other),
            'name': (all[other]!['language'] as Json)['name'],
          },
    ],
    'nav': menu(pages.keys.where((entry) => entry != 'privacy')),
    'footer': menu(pages.keys.where((entry) => entry != 'home')),
    'image': '$baseUrl/images/planet-builder-idle-feature-graphic.jpg',
    'imageAlt': common['graphicAlt'],
    'graphic': page == 'home',
    'hasVideos': page == 'home' || page == 'socials',
    'cta': page == 'home'
        ? {'title': section['ctaTitle'], 'text': section['ctaText']}
        : text['cta'],
  };
  if (page == 'planets') {
    data['image'] = '$baseUrl/images/planets/planet-builder-idle-iris.webp';
    data['imageAlt'] = section['shareAlt'];
    data['systems'] = systemsOf(section, language, systems, cells);
  }
  if (page == 'home') {
    for (final list in ['features', 'screenshots']) {
      data[list] = [
        for (final item in (site[list] as List).cast<Json>())
          {...item, ...(section[list] as Json)[item['id']] as Json},
      ];
    }
  }
  if (page == 'home' || page == 'socials') {
    data['trailerCaption'] = section['trailerCaption'];
    data['shorts'] = [
      for (final short in (site['shorts'] as List).cast<Json>().take(
        page == 'home' ? site['homeShorts'] as int : 1000,
      ))
        {
          ...short,
          'label': fill(common['playShort'] as String, {
            'title': short['title'] as String,
          }),
          'alt': fill(common['shortAlt'] as String, {
            'title': short['title'] as String,
          }),
        },
    ];
  }
  if (page == 'patch-notes') {
    data['releases'] = [
      for (final release in (site['releases'] as List).cast<Json>())
        releaseOf(release, section, language),
    ];
  }

  data['jsonLd'] = const JsonEncoder.withIndent('  ').convert({
    '@context': 'https://schema.org',
    '@graph': page == 'home'
        ? homeGraph(section, text, url)
        : pageGraph(page, section, common, data, language, url, code),
  });

  final context = <String, dynamic>{
    ...text,
    'links': links,
    'playLink':
        '${links['play']}&amp;utm_source=website&amp;utm_medium=web'
        '&amp;utm_campaign=organic',
    'paths': {'home': path('home', code)},
    'trailer': site['trailer'],
    'page': data,
  };
  data['body'] = page == 'privacy'
      ? read('src/privacy/$code.html').trimRight()
      : render(template(page), [context]).trimRight();
  return render(template('layout'), [context]);
}

List<Json> systemsOf(
  Json text,
  Json language,
  List<Json> systems,
  List<int> cells,
) => [
  for (final (index, system) in systems.indexed)
    {
      'id': system['id'],
      'number': index + 1,
      ...(text['systems'] as Json)[system['id']] as Json,
      'title': fill(text['systemTitle'] as String, {
        'number': index + 1,
        'name':
            ((text['systems'] as Json)[system['id']] as Json)['name'] as String,
      }),
      'range': fill(text['systemRange'] as String, {
        'first': index * 10 + 1,
        'last': index * 10 + 10,
      }),
      'planets': [
        for (final (place, slug) in (system['planets'] as List).indexed)
          () {
            final planet = (text['planets'] as Json)[slug] as Json;
            final number = index * 10 + place + 1;
            return {
              ...planet,
              'slug': slug,
              'position': number,
              'place': '${index + 1}-${place + 1}',
              'label': fill(text['planetNumber'] as String, {'number': number}),
              'alt': fill(text['planetAlt'] as String, {
                'name': planet['name'] as String,
                'number': number,
              }),
              'cells': fill(text['cells'] as String, {
                'cells': formatNumber(cells[place], language),
              }),
            };
          }(),
      ],
    },
];

Json releaseOf(Json release, Json text, Json language) {
  final version = release['version'] as String;
  final notes = (text['releases'] as Json)[version] as Json;
  return {
    ...notes,
    'anchor': 'v${version.replaceAll('.', '-')}',
    'heading': fill(text['version'] as String, {
      'version': version,
      'title': notes['title'] as String,
    }),
    'date': release['date'],
    'when': formatDate(release['date'] as String, language),
    'hasFixes': (notes['fixes'] as List).isNotEmpty,
  };
}

// ---- What search engines read ----------------------------------------------

const gameId = {'@id': 'https://shadowsimd.github.io/#game'};

/// Every language of the game and of the site.
List<Object?> homeGraph(Json home, Json text, String url) {
  final links = site['links'] as Json;
  final developer = {'@id': '$baseUrl/#developer'};
  final trailer = site['trailer'] as Json;
  final screenshots = (site['screenshots'] as List).cast<Json>();
  final play = links['play'];
  return [
    {
      '@type': 'WebSite',
      '@id': '$baseUrl/#website',
      'url': '$baseUrl/',
      'name': 'Planet Builder Idle',
      'inLanguage': languages,
      'publisher': developer,
    },
    {
      '@type': 'Person',
      ...developer,
      'name': 'Simon Déry',
      'url': '$baseUrl/',
      'email': links['email'],
      'sameAs': [
        links['youtube'],
        links['instagram'],
        links['tiktok'],
        'https://play.google.com/store/apps/developer?id=Simon+D%C3%A9ry',
      ],
    },
    {
      '@type': ['VideoGame', 'MobileApplication'],
      ...gameId,
      'name': 'Planet Builder Idle',
      'url': url,
      'description': home['gameDescription'],
      'image': '$baseUrl/images/icon-512.png',
      'screenshot': [
        for (final id in ['iris', 'team', 'workers', 'skillTree', 'challenges'])
          '$baseUrl/images/screenshots/planet-builder-idle-'
              '${screenshots.firstWhere((s) => s['id'] == id)['file']}.webp',
      ],
      'genre': home['genres'],
      'keywords': home['keywords'],
      'applicationCategory': 'GameApplication',
      'applicationSubCategory': 'Idle game',
      'operatingSystem': 'Android',
      'gamePlatform': 'Android',
      'playMode': 'SinglePlayer',
      'inLanguage': ['en', 'fr'],
      'contentRating': 'Everyone',
      'isAccessibleForFree': true,
      'datePublished': '2026-11-22',
      'installUrl': play,
      'downloadUrl': play,
      'sameAs': [play],
      'author': developer,
      'publisher': developer,
      'trailer': {'@id': '$baseUrl/#trailer'},
      'offers': {
        '@type': 'Offer',
        'price': '0',
        'priceCurrency': 'USD',
        'availability': 'https://schema.org/InStock',
        'url': play,
      },
    },
    {
      '@type': 'VideoObject',
      '@id': '$baseUrl/#trailer',
      'name': home['trailerName'],
      'description': home['trailerDescription'],
      'thumbnailUrl': 'https://i.ytimg.com/vi/${trailer['id']}/hqdefault.jpg',
      'uploadDate': trailer['uploadDate'],
      'duration': trailer['duration'],
      'embedUrl': 'https://www.youtube.com/embed/${trailer['id']}',
      'contentUrl': 'https://www.youtube.com/watch?v=${trailer['id']}',
    },
    {
      '@type': 'FAQPage',
      '@id': '$url#faq',
      'mainEntity': [
        for (final entry in (home['faq'] as List).cast<Json>())
          {
            '@type': 'Question',
            'name': plain(entry['question'] as String),
            'acceptedAnswer': {
              '@type': 'Answer',
              'text': plain(entry['answer'] as String),
            },
          },
      ],
    },
  ];
}

List<Object?> pageGraph(
  String page,
  Json section,
  Json common,
  Json data,
  Json language,
  String url,
  String code,
) => [
  {
    '@type': page == 'planets' ? 'CollectionPage' : 'WebPage',
    '@id': '$url#page',
    'url': url,
    'name': section['pageName'],
    'inLanguage': language['htmlLang'],
    'about': {
      '@type': ['VideoGame', 'MobileApplication'],
      ...gameId,
      'name': 'Planet Builder Idle',
      'url': '$baseUrl/',
    },
    'isPartOf': {'@id': '$baseUrl/#website'},
    if (page == 'patch-notes' || page == 'privacy')
      'dateModified': (site['updated'] as Json)[page],
    if (page == 'planets')
      'mainEntity': {
        '@type': 'ItemList',
        'numberOfItems': [
          for (final system in data['systems'] as List<Json>)
            ...system['planets'] as List,
        ].length,
        'itemListElement': [
          for (final system in data['systems'] as List<Json>)
            for (final planet in (system['planets'] as List).cast<Json>())
              {
                '@type': 'ListItem',
                'position': planet['position'],
                'name': planet['name'],
                'url': '$url#${planet['slug']}',
                'image':
                    '$baseUrl/images/planets/'
                    'planet-builder-idle-${planet['slug']}.webp',
              },
        ],
      },
  },
  {
    '@type': 'BreadcrumbList',
    'itemListElement': [
      {
        '@type': 'ListItem',
        'position': 1,
        'name': 'Planet Builder Idle',
        'item': '$baseUrl${path('home', code)}',
      },
      {
        '@type': 'ListItem',
        'position': 2,
        'name': common[pages[page]!.section],
        'item': url,
      },
    ],
  },
];

String buildSitemap() {
  final images = {
    'home': [
      'icon-512.png',
      'planet-builder-idle-feature-graphic.jpg',
      for (final shot in (site['screenshots'] as List).cast<Json>())
        'screenshots/planet-builder-idle-${shot['file']}.webp',
    ],
    'planets': [
      for (final system in (site['systems'] as List).cast<Json>())
        for (final slug in system['planets'] as List)
          'planets/planet-builder-idle-$slug.webp',
    ],
  };
  final xml = StringBuffer('''
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:image="http://www.google.com/schemas/sitemap-image/1.1">
''');
  for (final language in languages) {
    for (final page in pages.keys) {
      if (!hasPage(page, language)) continue;
      xml
        ..writeln('  <url>')
        ..writeln('    <loc>$baseUrl${path(page, language)}</loc>')
        ..writeln('    <lastmod>${(site['updated'] as Json)[page]}</lastmod>');
      for (final image in images[page] ?? const <String>[]) {
        xml.writeln(
          '    <image:image><image:loc>$baseUrl/images/$image</image:loc>'
          '</image:image>',
        );
      }
      xml.writeln('  </url>');
    }
  }
  xml.writeln('</urlset>');
  return '$xml';
}

// ---- Templates -------------------------------------------------------------

final _templates = <String, String>{};

/// A template with its shared parts (`{{>name}}` = `_name.html`) put in.
String template(String name) =>
    _templates[name] ??= read('src/templates/$name.html').replaceAllMapped(
      RegExp(r'^\{\{>(\w+)\}\}\n', multiLine: true),
      (match) => template('_${match[1]}'),
    );

/// Fills [source]: `{{a.b}}` is a value, `{{a.b|attr}}` one for an HTML
/// attribute, and the lines between `{{#a}}` and `{{/a}}` repeat for each
/// item of a list, or show when it is true. `{{.}}` is the item itself.
String render(String source, List<dynamic> scopes) {
  final section = RegExp(
    r'^\{\{#([\w.]+)\}\}\n(.*?)^\{\{/\1\}\}\n',
    multiLine: true,
    dotAll: true,
  );
  return source.splitMapJoin(
    section,
    onMatch: (match) {
      final value = lookUp(match[1]!, scopes);
      final body = match[2]!;
      if (value is List) {
        return [
          for (final item in value) render(body, [...scopes, item]),
        ].join();
      }
      return value == true ? render(body, scopes) : '';
    },
    onNonMatch: (text) =>
        text.replaceAllMapped(RegExp(r'\{\{([\w.]+)(\|attr)?\}\}'), (match) {
          final value = '${lookUp(match[1]!, scopes)}';
          return match[2] == null ? value : attribute(value);
        }),
  );
}

dynamic lookUp(String key, List<dynamic> scopes) {
  if (key == '.') return scopes.last;
  final parts = key.split('.');
  for (final scope in scopes.reversed) {
    if (scope is! Map || !scope.containsKey(parts.first)) continue;
    dynamic value = scope;
    for (final part in parts) {
      if (value is! Map || !value.containsKey(part)) {
        throw StateError('No text or value called "$key"');
      }
      value = value[part];
    }
    return value;
  }
  throw StateError('No text or value called "$key"');
}

/// [html] without its tags.
String plain(String html) => html.replaceAll(RegExp('<[^>]+>'), '');

String attribute(String html) =>
    plain(html)
        .replaceAll(RegExp(r'&(?!\w+;)'), '&amp;')
        .replaceAll('"', '&quot;');

// ---- Checks ----------------------------------------------------------------

/// Links and pictures that go nowhere, repeated ids, forgotten placeholders.
void checkPage(String file, String html, Map<String, String> output) {
  if (!file.endsWith('.html')) return;
  final leftover = RegExp(r'\{\{?[\w.|]+\}').firstMatch(html);
  if (leftover != null) problems.add('$file: ${leftover[0]} was not filled in');
  Set<String> idsOf(String html) => {
    for (final match in RegExp(r'\bid="([^"]+)"').allMatches(html)) match[1]!,
  };
  final ids = RegExp(r'\bid="([^"]+)"').allMatches(html).length;
  if (ids != idsOf(html).length) problems.add('$file: an id is repeated');
  for (final match in RegExp('(?:href|src)="([/#][^"]*)"').allMatches(html)) {
    final [target, ...anchor] = match[1]!.split('#');
    final page = target.isEmpty ? file : target.substring(1);
    final name = page.isEmpty || page.endsWith('/')
        ? '${page}index.html'
        : page;
    final exists = output.containsKey(name) || File('$root/$name').existsSync();
    if (!exists) {
      problems.add('$file: ${match[1]} does not exist');
    } else if (anchor.isNotEmpty &&
        !idsOf(output[name] ?? read(name)).contains(anchor.first)) {
      problems.add('$file: ${match[1]} has no such place');
    }
  }
}
