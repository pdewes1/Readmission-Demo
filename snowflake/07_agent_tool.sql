-- 07  NOT USED by the agent. Kept as an alternative; the agent reads score facts through Data 360.
-- The one thing the agent may ask Snowflake: what drove this patient's score?
-- It returns recorded inputs and points. It does not predict, and it returns no name or MRN.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

create or replace secure function agent.score_drivers(p_patient_key varchar)
returns variant
language sql
as
$$
  select coalesce(
    get(array_agg(object_construct(
      'found', true,
      'model_version', s.model_version,
      'lace_total', s.lace_total,
      'risk_tier', s.risk_tier,
      'drivers', array_construct(
        object_construct('driver','Length of stay','recorded',s.los_days || ' days','points',s.l_pts),
        object_construct('driver','Emergency admission','recorded',iff(s.is_emergent,'yes','no'),'points',s.a_pts),
        object_construct('driver','Other conditions','recorded',s.comorbidity_raw || ' comorbidity points','points',s.c_pts),
        object_construct('driver','Emergency visits, prior 6 months','recorded',s.ed_visits || ' visits','points',s.e_pts))
    )), 0)::variant,
    object_construct('found', false)::variant)
  from gold.lace_score_t s
  join gold.eligible_discharge_t d on d.encounter_id = s.encounter_id
  join silver.patient_t p on p.patient_id = s.patient_id
  where p.patient_key = p_patient_key
$$;

grant usage on function READMIT.AGENT.SCORE_DRIVERS(varchar) to role AGENT_TOOL_CALLER;

-- Test: one real key, then one that doesn't exist.
set test_key = (select patient_key from silver.patient_t where patient_id = 'P001');
select agent.score_drivers($test_key);
select agent.score_drivers('no-such-key');

-- Option A: Snowflake-managed MCP server.
create or replace mcp server agent.readmit_tools from specification $$
tools:
  - name: "score_drivers"
    title: "Readmission score drivers"
    type: "GENERIC"
    identifier: "READMIT.AGENT.SCORE_DRIVERS"
    description: "Returns the recorded inputs and points behind one patient's LACE score. Requires a patient key. Does not predict, diagnose or recommend treatment."
    annotations:
      readOnlyHint: true
      destructiveHint: false
      idempotentHint: true
      openWorldHint: false
    config:
      type: "function"
      warehouse: "READMIT_WH"
      query_timeout: 20
      input_schema:
        type: "object"
        properties:
          p_patient_key:
            type: "string"
            description: "Pseudonymous patient key from the worklist"
        required: ["p_patient_key"]
$$;
-- CREATE OR REPLACE drops grants, so keep this line with it.
grant usage on mcp server READMIT.AGENT.READMIT_TOOLS to role AGENT_TOOL_CALLER;
grant database role SNOWFLAKE.CORTEX_AGENT_USER to role AGENT_TOOL_CALLER;
-- URL: https://YOUR-ORG-YOUR-ACCOUNT.snowflakecomputing.com/api/v2/databases/READMIT/schemas/AGENT/mcp-servers/READMIT_TOOLS
-- Use hyphens, not underscores, in the host name.

-- Option B: Apex callout to the SQL API with a 30-day token. Use it if Option A isn't working in two hours.
-- Copy the token once, straight into a Salesforce Named Credential. Never paste it in code or chat.
-- Snowflake may require a network policy on this user first; the error message will say so.
-- create user if not exists AGENT_SVC type = service default_role = AGENT_TOOL_CALLER default_warehouse = READMIT_WH;
-- grant role AGENT_TOOL_CALLER to user AGENT_SVC;
-- alter user AGENT_SVC add programmatic access token AGENTFORCE_DEMO role_restriction = 'AGENT_TOOL_CALLER' days_to_expiry = 30;
