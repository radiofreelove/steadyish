import 'dart:convert';

/// A complete, valid payload with one or two items per section.
///
/// Codegen signs it for the shared vectors, and the Dart tests change one
/// thing in it at a time.
Map<String, Object?> samplePayload() =>
    jsonDecode(_payload) as Map<String, Object?>;

final String _sha = 'a1b2c3d4e5f6${'0' * 52}';

final String _payload =
    '''
{
  "format": "steadyish.edition",
  "version": 1,
  "edition_date": "2027-01-18",
  "published_at": "2027-01-18T11:13:02Z",
  "weekly_drop": [
    {
      "id": "8a41b2c0-7d1e-4b3a-9c52-1a2b3c4d5e6f",
      "kind": "caregiver_study",
      "badge": "Trial: breathing",
      "headline": "Five minutes of slow sighing lifted mood more than meditation did.",
      "why_this_helps_at_40": "If sitting still with your eyes closed makes you want to climb the walls, you have company.",
      "key_takeaways": [
        {"label": "The move", "text": "Two short inhales through the nose, then one long exhale."},
        {"label": "The catch", "text": "The trial enrolled healthy adults, not cancer caregivers."}
      ],
      "skeptic_note": "A small nudge, not a substitute for sleep or paid leave.",
      "primary_source": {
        "title": "Brief structured respiration practices enhance mood and reduce physiological arousal",
        "publisher": "Cell Reports Medicine",
        "url": "https://doi.org/10.1016/j.xcrm.2022.100895",
        "published_on": "2023-01-10"
      },
      "audit": {
        "rules_passed": 56,
        "drafter_model": "gemini-helium",
        "auditor_models": ["@cf/meta/llama-4-scout-17b-16e-instruct", "@cf/mistralai/mistral-small-3.1-24b-instruct"]
      }
    }
  ],
  "lifelines": [
    {
      "id": "cleaning-for-a-reason",
      "name": "Cleaning for a Reason",
      "category": "house_and_meals",
      "kids_only": false,
      "tagline": "Free home cleaning during cancer treatment.",
      "what_it_actually_is": "Matches homes with local cleaners who donate their time.",
      "who_really_qualifies": "People in active cancer treatment.",
      "the_catch": "It depends on whether a partner cleaner works near you.",
      "apply_minutes": 5,
      "url": "https://cleaningforareason.org/patients/",
      "live_status": "open",
      "status_note": "Form was open at the last check.",
      "last_checked_at": "2027-01-18T11:10:00Z"
    }
  ],
  "resets": [
    {
      "id": "parked-car-before-clinic",
      "situation": "parked_car_before_clinic",
      "title": "Level P3, engine off",
      "subtitle": "90 seconds before you walk into the building",
      "duration_seconds": 95,
      "evidence_mechanism": "cyclic_sighing_rct",
      "skeptic_note": "One trial, healthy adults. Mood got better. Heart rate looked the same in every group.",
      "citation_url": "https://doi.org/10.1016/j.xcrm.2022.100895",
      "haptic_pattern": {"cycles": 9, "inhale_ms": 2000, "top_up_inhale_ms": 1000, "exhale_ms": 6000, "pause_ms": 1000, "intensity_milli": 550},
      "audio": {
        "url": "https://readsteadyish.com/audio/v1/parked-car-before-clinic.a1b2c3d4e5f6.m4a",
        "sha256": "$_sha",
        "duration_seconds": 95,
        "bytes": 768412,
        "voice_id": "steadyish-dry-warm-v1",
        "codec": "aac-lc-64k-mono-48k"
      },
      "transcript": "Okay. Engine is off. Keep your eyes open if closing them feels weird."
    },
    {
      "id": "sunday-dread",
      "situation": "sunday_dread",
      "title": "Sunday, 7 PM",
      "subtitle": "Two minutes to make the week smaller",
      "duration_seconds": 135,
      "evidence_mechanism": "dyadic_coping",
      "skeptic_note": "Couples who cope as a team report feeling better. That is a link, not proof.",
      "citation_url": "https://doi.org/10.3389/fpsyg.2020.594015",
      "haptic_pattern": {"cycles": 11, "inhale_ms": 4000, "top_up_inhale_ms": 0, "exhale_ms": 6000, "pause_ms": 2000, "intensity_milli": 500},
      "audio": null,
      "transcript": "Sunday night. The week is standing in the doorway."
    }
  ],
  "shield_scripts": [
    {
      "id": "errands-tuesday",
      "category": "concrete_errand_delegation",
      "title": "Turn vague offers into real errands",
      "prompt_hint": "When someone says to let them know if you need anything.",
      "body": "Thank you, [Name]. The most helpful thing is groceries on the porch [Day] after 5."
    }
  ],
  "still_us_prompts": [
    {"id": "fake-trip-48h", "title": "Fake 48-hour getaway", "body": "Pick one city and only talk about what we eat first.", "minutes": 5}
  ],
  "crisis_helplines": [
    {"name": "988 Suicide & Crisis Lifeline", "action_label": "Call or text 988", "phone_or_sms": "988", "url": "https://988lifeline.org", "availability": "Free, confidential, 24/7 (US)", "chat_url": "https://988lifeline.org/chat/", "supports_sms": true, "sms_body": null, "reassurance": "988 is for any rough night or emotional distress, not only suicide."},
    {"name": "Cancer Support Helpline", "action_label": "Call 888-793-9355", "phone_or_sms": "888-793-9355", "url": "https://www.cancersupportcommunity.org/cancer-support-helpline", "availability": "Free (US)", "chat_url": null, "supports_sms": false, "sms_body": null, "reassurance": null}
  ],
  "retired_ids": ["old-program"]
}
''';
