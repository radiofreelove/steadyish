-- Steadyish D1 schema, version 2. Idempotent: safe to run more than once.
-- Adds targeted secondary indexes for hot StateStore queries.

CREATE INDEX IF NOT EXISTS idx_spend_run_stage
  ON ai_spend_ledger(run_id, stage);

CREATE INDEX IF NOT EXISTS idx_neuron_run
  ON neuron_ledger(run_id);

CREATE INDEX IF NOT EXISTS idx_published_items_active
  ON published_items(item_kind, edition_date DESC, updated_at DESC, item_id)
  WHERE status = 'active';

CREATE INDEX IF NOT EXISTS idx_published_items_retired
  ON published_items(item_id)
  WHERE status = 'retired';

CREATE INDEX IF NOT EXISTS idx_candidates_purge_due
  ON candidates(decision_at)
  WHERE source_text IS NOT NULL AND license_tier != 'public_domain';

CREATE INDEX IF NOT EXISTS idx_editions_published_at
  ON editions(published_at);
