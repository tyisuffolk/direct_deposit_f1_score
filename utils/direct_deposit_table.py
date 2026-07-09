import os
import sys
from pathlib import Path
from typing import Any

import snowflake.connector
from dotenv import load_dotenv



'''
This file is used to run the cortex classification function and
insert the data into a table.
There is a check function to check how many records need are left to run through cortex
'''
PROJECT_ROOT = Path(__file__).resolve().parents[1]
ENV_FILE = PROJECT_ROOT / ".env"
SQL_DIR = Path(__file__).parent / "sql"
def require_env(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value


def resolve_project_path(path_value: str) -> Path:
    path = Path(path_value).expanduser()
    if not path.is_absolute():
        path = PROJECT_ROOT / path
    return path.resolve()


def optional_env(name: str) -> str | None:
    value = os.getenv(name)
    return value if value else None


def snowflake_connection_params() -> dict[str, Any]:
    private_key_file = resolve_project_path(require_env("SNOWFLAKE_PRIVATE_KEY_FILE"))
    if not private_key_file.exists():
        raise FileNotFoundError(
            f"SNOWFLAKE_PRIVATE_KEY_FILE does not exist: {private_key_file}"
        )

    params: dict[str, Any] = {
        "account": require_env("SNOWFLAKE_ACCOUNT"),
        "user": require_env("SNOWFLAKE_USER"),
        "authenticator": "SNOWFLAKE_JWT",
        "private_key_file": str(private_key_file),
        "warehouse": require_env("SNOWFLAKE_WAREHOUSE"),
        "database": require_env("SNOWFLAKE_DATABASE"),
        "schema": require_env("SNOWFLAKE_SCHEMA"),
    }


    role = optional_env("SNOWFLAKE_ROLE")
    if role:
        params["role"] = role

    return params


def connect_to_snowflake() -> snowflake.connector.SnowflakeConnection:
    load_dotenv(ENV_FILE)
    return snowflake.connector.connect(**snowflake_connection_params())


def run_cortex_query():
    query_path = SQL_DIR / "direct_deposit.sql"

    with open(query_path, "r", encoding="utf-8") as file:
        query = file.read()

    with connect_to_snowflake() as conn:
        with conn.cursor() as cur:
            cur.execute(query)

            rows = cur.fetchall()
            print(rows)


def run_data_remain_check():
    query_path = SQL_DIR / "remaining_data.sql"
    with open(query_path, "r", encoding="utf-8") as file:
        query = file.read()

    with connect_to_snowflake() as conn:
        with conn.cursor() as cur:
            cur.execute(query)
            row = cur.fetchone()

    remaining_records = row[0] if row else 0
    print(f"Remaining records: {remaining_records}")
    return remaining_records


def run_until_complete():
    remaining_records = run_data_remain_check()

    while remaining_records > 0:
        previous_remaining = remaining_records
        run_cortex_query()
        remaining_records = run_data_remain_check()
        print(f"Current remaining records:{remaining_records}")
        if remaining_records >= previous_remaining:
            raise RuntimeError(
                "Remaining record count did not decrease. Stopping to avoid an infinite loop."
            )

    print("No remaining records.")

if __name__ == "__main__":
    run_until_complete()
