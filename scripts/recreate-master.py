#!/usr/bin/env python3
"""Create and verify the initial master using an interactive terminal."""
import getpass
import glob
import json
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
from urllib.error import HTTPError
from urllib.request import Request, urlopen

PROJECT = "xeayrssxpuynlksdmyay"
MASTER_EMAIL = "leopegor523@gmail.com"
PUBLISHABLE = "sb_publishable_NsE3TIFFaaCCw8CAAHPrDw_rIiSbJ1S"


def request(path, key, body, *, token=None, method="POST"):
    headers = {"apikey": key, "content-type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = Request(
        f"https://{PROJECT}.supabase.co/{path}",
        data=None if body is None else json.dumps(body).encode(),
        headers=headers,
        method=method,
    )
    with urlopen(req, timeout=20) as result:
        return json.load(result)


def service_key():
    candidates = glob.glob(str(Path.home() / ".npm/_npx/*/node_modules/.bin/supabase"))
    cli = shutil.which("supabase") or next(iter(candidates), None)
    if not cli:
        raise RuntimeError("Supabase CLI indisponível")
    process = subprocess.run(
        [cli, "projects", "api-keys", f"--remote={PROJECT}",
         "--reveal", "--output-format", "json"],
        capture_output=True, check=True, text=True,
    )
    return next(
        key["api_key"] for key in json.loads(process.stdout)["keys"]
        if key["name"] == "service_role"
    )


def login(email, password):
    return request(
        "auth/v1/token?grant_type=password", PUBLISHABLE,
        {"email": email, "password": password},
    )


def main():
    if len(sys.argv) != 2:
        sys.exit("Informe o caminho do comando de conexão PostgreSQL.")
    if not sys.stdin.isatty():
        sys.exit("Execute em um terminal interativo para ocultar a senha.")
    password = getpass.getpass(f"Nova senha de {MASTER_EMAIL} (entrada oculta): ")
    confirmation = getpass.getpass("Repita a senha (entrada oculta): ")
    if password != confirmation or not 12 <= len(password.encode("utf-8")) <= 72:
        sys.exit("Use a mesma senha nas duas entradas, de 12 a 72 bytes.")
    del confirmation

    role_key = service_key()
    candidate_email = f"validade-reset-{secrets.token_hex(12)}@example.com"
    candidate = request(
        "auth/v1/admin/users", role_key,
        {"email": candidate_email, "password": password, "email_confirm": True},
        token=role_key,
    )["id"]
    try:
        if login(candidate_email, password)["user"]["id"] != candidate:
            raise RuntimeError("Identidade candidata divergente")
    except Exception:
        request(f"auth/v1/admin/users/{candidate}", role_key, None,
                token=role_key, method="DELETE")
        raise

    script = Path(__file__).with_name("reset-branch-users.sql")
    with script.open() as source:
        result = subprocess.run(
            [sys.argv[1], "psql", "-w", "-X", "-q", "-v", f"candidate={candidate}",
             "-v", f"master_email={MASTER_EMAIL}"],
            stdin=source, capture_output=True, text=True,
        )
    if result.returncode:
        try:
            account = request(f"auth/v1/admin/users/{candidate}", role_key, None,
                              token=role_key, method="GET")
            if account["email"] == candidate_email:
                request(f"auth/v1/admin/users/{candidate}", role_key, None,
                        token=role_key, method="DELETE")
        except Exception:
            print("A conta candidata precisa ser conferida antes de uma nova tentativa.", file=sys.stderr)
        print(result.stderr, file=sys.stderr)
        sys.exit("A transação precisa ser conferida antes de nova tentativa.")

    session = login(MASTER_EMAIL, password)
    if session["user"]["id"] != candidate or not request(
        "rest/v1/rpc/is_central_administrator", PUBLISHABLE, {},
        token=session["access_token"],
    ):
        sys.exit("Virada concluída, mas a autorização central precisa ser verificada.")
    print("Virada concluída. Login e permissão central confirmados no Supabase.")


if __name__ == "__main__":
    try:
        main()
    except HTTPError as error:
        sys.exit(f"O Supabase retornou HTTP {error.code}. Confira o estado antes de repetir.")
    except (RuntimeError, subprocess.SubprocessError, OSError, KeyError) as error:
        sys.exit(f"Operação interrompida ({type(error).__name__}). Confira o estado antes de repetir.")
