import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';

import 'fake_cloud.dart';
import 'fake_workers.dart';

/// A key pair that exists only in tests.
final Uint8List testSeed = Uint8List.fromList(List.generate(32, (i) => i + 1));

/// A keyring in which the test key is the active one.
Future<EditionKeyring> testKeyring() async {
  final signer = await Ed25519Signer.fromSeed(testSeed);
  return EditionKeyring.fromJson({
    'algorithm': 'ed25519',
    'active_key_id': '2027-01',
    'next_key_id': '2027-02',
    'keys': {
      '2027-01': base64Encode(signer.publicKey),
      '2027-02': base64Encode(repo.keyring.keys['2027-02']!),
    },
  });
}

/// A card that passes every rule, as the pipeline would save it.
Map<String, Object?> sampleCard(String id, {String? headline}) => {
  'id': id,
  'kind': 'caregiver_study',
  'badge': 'New study',
  'headline': headline ?? 'A sleep program helped partners get more rest',
  'why_this_helps_at_40':
      'You are up at 3 a.m. counting pill bottles. This is about you.',
  'key_takeaways': [
    {
      'label': 'What they found',
      'text': 'Partners in the program slept more than partners who were not.',
    },
    {'label': 'How it ran', 'text': 'It took six weeks, by phone.'},
  ],
  'skeptic_note':
      'One small study, and nobody could be fooled about which '
      'group they were in.',
  'primary_source': {
    'title': 'A sleep program for partners of people with cancer',
    'publisher': 'Psycho-Oncology',
    'url': 'https://doi.org/10.1002/pon.70001',
    'published_on': '2027-01-09',
  },
  'audit': {
    'rules_passed': 56,
    'drafter_model': repo.models.draft.modelId,
    'auditor_models': [
      repo.models.auditQuotes.primary.modelId,
      repo.models.auditSkepticSafety.primary.modelId,
    ],
  },
};

/// The finished edition that a visitor would get, or null.
Future<Edition?> readerSees(FakeCloud cloud, FakeWorkers workers) async {
  final file = workers
      .live[repo.site.cloudflare.editionWorker]
      ?.files['/edition/v1/latest.json'];
  if (file == null) return null;
  final keyring = await testKeyring();
  return (await EditionVerifier(trustedKeys: keyring.keys).verify(
    file,
    watermark: const WatermarkGuard(),
    now: DateTime.utc(2028),
  )).edition;
}
