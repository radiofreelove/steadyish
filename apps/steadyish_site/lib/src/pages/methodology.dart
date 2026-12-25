import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// How a card gets made, and everything that can stop it.
SitePage methodologyPage(SiteInputs inputs) {
  final models = inputs.models;
  final caps = models.caps;
  final sources = inputs.publishers.difference({inputs.site.appName}).toList()
    ..sort();
  return SitePage(
    route: '/methodology',
    title: 'How Steadyish checks things',
    description:
        'Where the weekly cards come from, all ${RuleId.values.length} rules '
        'they must pass, which AI models do what, and what it all costs.',
    body: wall([
      const PaintedTitle(['How things', 'get checked'], paint: 'checked'),
      para(
        'An AI model writes a first draft. Plain code and two models from '
        'other companies then look for reasons to throw it out. Whatever is '
        'left gets signed and published, and a person can pull any card.',
        classes: 'lead',
      ),
      part('Where a card starts', [
        para(
          'With something public that you can open yourself. Right now that '
          'means ${_list(sources)}, plus the pages of the programs in the '
          'field guide. Every card links to its source.',
        ),
        para(
          'A study is looked up with Crossref before it is used, and dropped '
          'if it was retracted. The same lookup runs again every week for '
          'studies we already cite.',
        ),
      ]),
      part('What Open means', [
        para(
          'Once a week a program visits the site of everything in the field '
          'guide. An entry is marked Open only when the program\'s own page '
          'says it is taking people. If the page turns automated visitors '
          'away, or the wording is unclear, the entry says Verify on Site. '
          'You will see that label a lot. We would rather be vague than send '
          'you to a closed door. [All four labels are explained in the field '
          'guide](/field-guide#statuses).',
        ),
      ]),
      part('Two auditors from other companies', [
        para(
          'Google\'s model writes, so Google\'s model does not get to grade. '
          'Quotes, numbers and eligibility go to '
          '${models.auditQuotes.primary.modelId}, made by Meta. Tone and '
          'safety go to ${models.auditSkepticSafety.primary.modelId}, made by '
          'Mistral AI. Both run on Cloudflare.',
        ),
        para(
          'The first one has to back up every fact with words from the source, '
          'and our own code checks that the words are really there. The second '
          'one answers six yes or no questions, such as whether a tired adult '
          'could read the card out loud without wincing. If either model '
          'objects, the card is set aside. It does not get rewritten until '
          'somebody says yes.',
        ),
      ]),
      section([
        h2([t('The ${RuleId.values.length} rules')]),
        div([
          para(
            'These are ordinary code, so they give the same answer on a Friday '
            'afternoon as on a Monday morning. Texts that turn down a bad '
            'pitch are excused from the tone rules, because they have to be '
            'able to name the miracle berry.',
          ),
        ], classes: 'part-body'),
        div(
          [for (final group in RuleGroup.values) ..._ruleGroup(group)],
          id: 'rules',
          classes: 'rules',
          attributes: const {'data-quoted': ''},
        ),
      ], classes: 'part'),
      part('The signature', [
        para(
          'Each edition is signed with a private key before it goes out. The '
          'app carries the matching public key and refuses a file that was '
          'changed on the way, or an old edition dressed up as a new one. A '
          'recording has to match its fingerprint before it plays.',
        ),
      ]),
      part('The voice', [
        para(
          'The spoken resets come from ${models.voice.modelId}, Google\'s '
          'text-to-speech model. It is a computer reading a script we wrote. '
          'Every word is printed under the play button.',
        ),
      ]),
      part('What the AI gets to see', [
        para(
          'Public articles and our own scripts. Nothing you type, save or play '
          'goes to an AI model, because it never leaves your device.',
        ),
        para(
          'We tell Google not to store our requests. Google still keeps the '
          'prompts and answers of paying customers for 55 days to look for '
          'misuse, and offers no way to turn that off. All it would find is '
          'our homework.',
        ),
      ]),
      part('What it costs, and where it stops', [
        para(
          'Before each request, code writes the highest possible price into a '
          'ledger. If that would cross a limit, or the ledger cannot be '
          'reached, the request is never sent.',
        ),
        table([
          thead([
            tr([
              th([t('Limit')], scope: 'col'),
              th([t('Amount')], scope: 'col'),
            ]),
          ]),
          tbody([
            for (final (name, amount) in [
              ('One text request', caps.perCallHeliumMicroUsd),
              ('One recording', caps.perCallTtsMicroUsd),
              ('One day', caps.dailyHardStopMicroUsd),
              ('One month', caps.monthlyHardStopMicroUsd),
            ])
              tr([
                th([t(name)], scope: 'row'),
                td([t(formatMicroUsd(amount))]),
              ]),
          ]),
        ]),
      ]),
      part('Trial run', [
        para(
          'Before any card goes out, a person reads fifteen of them and '
          'listens to every recording. That trial has not run yet. The score '
          'will be printed here, whatever it is.',
        ),
      ], id: 'trial'),
      part('Who wrote what', [
        para(
          'The first programs, resets and texts were written with Claude, an '
          'AI model made by Anthropic, and checked against public sources on '
          '${longDate(inputs.seed.lifelines.first.lastCheckedAt)}. New weekly '
          'cards are drafted with ${models.draft.modelId}, made by Google. '
          'The prompts, the rules and the code are '
          '[public](${inputs.site.repositoryUrl}).',
        ),
      ]),
    ]),
  );
}

List<Component> _ruleGroup(RuleGroup group) {
  final rules = [
    for (final rule in RuleId.values)
      if (rule.group == group) rule,
  ];
  return [
    h3([t(group.title)]),
    ol([
      for (final rule in rules) li([t(rule.summary)]),
    ], start: rules.first.number),
  ];
}

String _list(List<String> names) =>
    '${names.take(names.length - 1).join(', ')} and ${names.last}';
