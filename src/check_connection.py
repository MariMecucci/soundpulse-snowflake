"""Interactive Snowflake connection smoke test; never persist credentials."""
from getpass import getpass

import snowflake.connector


def main():
    account = input("Snowflake account identifier (ORG-ACCOUNT): ").strip()
    user = input("Snowflake login username: ").strip()
    if not account or not user:
        raise SystemExit("Account identifier and username are required.")
    password = getpass("Snowflake password (hidden): ")
    passcode = getpass("MFA authenticator code, if applicable (Enter for push): ").strip()
    params = {
        "account": account,
        "user": user,
        "password": password,
        "authenticator": "username_password_mfa",
        "client_store_temporary_credential": False,
        "role": "SYSADMIN",
        "warehouse": "SOUNDPULSE_WH",
        "database": "SOUNDPULSE_DB",
        "schema": "RAW",
        "login_timeout": 90,
        "session_parameters": {"QUERY_TAG": "soundpulse:connection_check"},
    }
    if passcode:
        params["passcode"] = passcode
    print("Connecting; approve MFA if prompted.")
    try:
        with snowflake.connector.connect(**params) as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT CURRENT_ROLE(), CURRENT_WAREHOUSE(), CURRENT_DATABASE(), CURRENT_SCHEMA()")
                role, warehouse, database, schema = cur.fetchone()
                expected = ("SYSADMIN", "SOUNDPULSE_WH", "SOUNDPULSE_DB", "RAW")
                if (role, warehouse, database, schema) != expected:
                    raise SystemExit("Unexpected session context; stop before loading data.")
                print("Connection: OK")
                print(f"Role: {role}; Warehouse: {warehouse}; Database: {database}; Schema: {schema}")
    except snowflake.connector.Error as exc:
        raise SystemExit(f"Connection check failed (Snowflake error code: {exc.errno}). No data loaded.") from None


if __name__ == "__main__":
    main()
