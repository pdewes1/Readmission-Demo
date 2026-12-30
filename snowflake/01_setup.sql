-- 01  Account objects. Run once as ACCOUNTADMIN in a Snowsight worksheet.
-- Choose the Enterprise edition trial, in the same cloud region as your Salesforce org if you can.
use role accountadmin;

-- State the type: a trial may default to an adaptive warehouse, which Data 360's warehouse list leaves out.
create warehouse if not exists READMIT_WH
  warehouse_type = 'STANDARD' warehouse_size = xsmall auto_suspend = 60 auto_resume = true initially_suspended = true;

-- Stops the warehouse at 50 credits so a mistake can't drain the trial.
create or replace resource monitor READMIT_MONITOR
  with credit_quota = 50 frequency = monthly start_timestamp = immediately
  triggers on 80 percent do notify on 100 percent do suspend;
alter warehouse READMIT_WH set resource_monitor = READMIT_MONITOR;

-- Views use current_date(), so every session, including Data 360's, must agree on the time zone.
alter account set timezone = 'America/Chicago';

create database if not exists READMIT;
use database READMIT;
create schema if not exists SEED;    -- readable sample rows
create schema if not exists BRONZE;  -- raw FHIR JSON, append only
create schema if not exists SILVER;  -- typed views, latest version of each resource
create schema if not exists REF;     -- clinical reference lists and rule text
create schema if not exists GOLD;    -- LACE score, care gaps, worklist, cited facts
create schema if not exists SHARE;   -- the only schema Data 360 can see
create schema if not exists AGENT;   -- the only schema the agent tool can see

-- Data 360 reads SHARE and nothing else.
create role if not exists DATA360_READER;
grant usage on warehouse READMIT_WH to role DATA360_READER;
grant usage on database READMIT to role DATA360_READER;
grant usage on schema READMIT.SHARE to role DATA360_READER;

-- The agent can call one function and read no tables.
create role if not exists AGENT_TOOL_CALLER;
grant usage on warehouse READMIT_WH to role AGENT_TOOL_CALLER;
grant usage on database READMIT to role AGENT_TOOL_CALLER;
grant usage on schema READMIT.AGENT to role AGENT_TOOL_CALLER;

-- Lets you test as each role from your own login.
grant role DATA360_READER to role SYSADMIN;
grant role AGENT_TOOL_CALLER to role SYSADMIN;
