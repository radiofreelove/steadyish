## What this changes

<!-- One or two plain sentences. -->

## Why

<!-- Issue link, phase gate, or maintenance reason. -->

## Verification checklist

- [ ] `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos`, `./tool/api_docs.sh`, `dart test`, `dart run steadyish_engine codegen --check`, and `dart run steadyish_engine check` pass
- [ ] Every changed or added `RuleId` has both passing and failing tests (bug fixes start with a failing test)
- [ ] Docs updated in the same change (`docs/` indexed in `docs/README.md`, `wiki/` updated if user-facing, ADR added if architectural)
- [ ] Zero secrets, signing keys, drafts, copyrighted abstracts, or large `.m4a` binaries committed to git
- [ ] Gemini safety: `"store": false`, `x-goog-api-key` header only, post-Jan-2027 TTS integer rates, and `$10/mo` D1 hard stop intact
- [ ] Privacy & audio: Data Not Collected holds; `.m4a` SHA-256 verified before `AVAudioPlayer`; zero analytics/Firebase/3P Swift deps
- [ ] Soul & safety: Anti-woo/anti-toxic-positivity rules, offline `988` crisis card, Amanda dedication, and Chairside companion nod intact
- [ ] Accessibility: 4 palettes, blue ceiling, WCAG 2.2 floors, `3.1x` scaling, `Reduce Motion`, `Reduce Transparency`, and verbatim audio transcripts hold

## Human owner action needed

<!-- Secrets, audit sign-off, destructive delete, or Apple steps. Write "None" if nothing. -->
