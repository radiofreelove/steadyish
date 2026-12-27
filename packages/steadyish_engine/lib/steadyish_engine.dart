/// The Steadyish engine: checks programs, drafts and audits cards, records
/// audio, signs editions and deploys them.
///
/// Everything here runs on a schedule in GitHub Actions. Nothing here ever
/// sees a reader's data.
library;

export 'src/ai/auditors.dart';
export 'src/ai/budget_guard.dart';
export 'src/ai/gemini_text.dart';
export 'src/ai/gemini_voice.dart';
export 'src/ai/prompts.dart';
export 'src/alerts/github_issues.dart';
export 'src/alerts/run_log.dart';
export 'src/alerts/spend_watch.dart';
export 'src/audio/audio_studio.dart';
export 'src/audio/ffmpeg_encoder.dart';
export 'src/check/markdown_file.dart';
export 'src/check/repo_checks.dart';
export 'src/check/repo_tree.dart';
export 'src/cli/check_sentence.dart';
export 'src/cli/codegen_command.dart';
export 'src/cli/draft_reset.dart';
export 'src/cli/engine.dart';
export 'src/cli/engine_cli.dart';
export 'src/cli/engine_world.dart';
export 'src/cli/wiki_export.dart';
export 'src/config/repo_files.dart';
export 'src/config/setting_problem.dart';
export 'src/config/source_config.dart';
export 'src/data/d1_client.dart';
export 'src/data/records.dart';
export 'src/data/state_store.dart';
export 'src/deploy/cf_direct.dart';
export 'src/deploy/headers_file.dart';
export 'src/deploy/live_check.dart';
export 'src/deploy/site_deployer.dart';
export 'src/http/bounded_pool.dart';
export 'src/http/http_call.dart';
export 'src/http/public_address.dart';
export 'src/http/safe_http.dart';
export 'src/pipeline/drop_run.dart';
export 'src/pipeline/job.dart';
export 'src/publish/edition_publisher.dart';
export 'src/sources/crossref.dart';
export 'src/sources/page_text.dart';
export 'src/sources/source_reader.dart';
export 'src/watchdog/grant_watchdog.dart';
export 'src/watchdog/page_verdict.dart';
export 'src/watchdog/robots.dart';
