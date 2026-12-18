"""Connect the calendars chosen by the user to the existing IWE reader."""

import argparse
import fcntl
import hashlib
import json
import os
import shlex
import stat
import tempfile
import unicodedata
from pathlib import Path

API = "https://www.googleapis.com/calendar/v3"
AUTH_URI = "https://accounts.google.com/o/oauth2/auth"
TOKEN_URI = "https://oauth2.googleapis.com/token"
SCOPES = (
    "https://www.googleapis.com/auth/calendar.app.created",
    "https://www.googleapis.com/auth/calendar.readonly",
)
CREDENTIALS_HEADER = "# IWE calendar setup"
CREDENTIALS_KEYS = (
    "GOOGLE_REFRESH_TOKEN",
    "GOOGLE_CLIENT_ID",
    "GOOGLE_CLIENT_SECRET",
    "IWE_GOOGLE_CALENDAR_ACCOUNT",
)
SETUP_FIELDS = {
    "GOOGLE_REFRESH_TOKEN": "IWE_CALENDAR_SETUP_REFRESH_TOKEN",
    "GOOGLE_CLIENT_ID": "IWE_CALENDAR_SETUP_CLIENT_ID",
    "GOOGLE_CLIENT_SECRET": "IWE_CALENDAR_SETUP_CLIENT_SECRET",
    "IWE_GOOGLE_CALENDAR_ACCOUNT": "IWE_GOOGLE_CALENDAR_ACCOUNT",
}
SETUP_IDS = "IWE_CALENDAR_SETUP_IDS"
PENDING_HEADER = "# IWE pending calendar"


class SetupError(Exception):
    """A message safe to display without OAuth data."""


class UnconfirmedCreation(SetupError):
    """A create request may have been accepted by Google."""


def atomic_write(path, write, *, create=False):
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=path.parent, delete=False
    ) as stream:
        temporary = Path(stream.name)
        try:
            if not create and path.exists():
                os.fchmod(stream.fileno(), stat.S_IMODE(path.stat().st_mode))
            write(stream)
            stream.flush()
            os.fsync(stream.fileno())
            if create:
                # Do not replace credentials created outside this program.
                os.link(temporary, path)
            else:
                os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def read_client(path):
    try:
        client = json.loads(path.read_text(encoding="utf-8"))["installed"]
        client_id = client["client_id"]
        client_secret = client["client_secret"]
        if not all(
            isinstance(value, str) and value and not any(ch.isspace() for ch in value)
            for value in (client_id, client_secret)
        ):
            raise ValueError
    except (OSError, KeyError, TypeError, ValueError):
        raise SetupError(
            "Укажите файл клиента Google для настольного приложения."
        ) from None
    return {
        "client_id": client_id,
        "client_secret": client_secret,
        "auth_uri": AUTH_URI,
        "token_uri": TOKEN_URI,
    }


def saved_credentials(path, client):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    if (
        not stat.S_ISREG(info.st_mode)
        or stat.S_IMODE(info.st_mode) != 0o600
        or info.st_uid != os.getuid()
    ):
        raise SetupError("Файл доступа должен принадлежать вам и иметь права 0600.")
    lines = path.read_text(encoding="utf-8").splitlines()
    try:
        header, *assignments = lines
        if header != CREDENTIALS_HEADER:
            raise ValueError
        values = {}
        for line in assignments:
            key, value = line.split("=", 1)
            if key in values:
                raise ValueError
            (values[key],) = shlex.split(value)
        if set(values) == {*SETUP_FIELDS.values(), SETUP_IDS}:
            values = {key: values[field] for key, field in SETUP_FIELDS.items()}
        if (
            set(values) != set(CREDENTIALS_KEYS)
            or values["GOOGLE_CLIENT_ID"] != client["client_id"]
            or values["GOOGLE_CLIENT_SECRET"] != client["client_secret"]
        ):
            raise ValueError
    except ValueError:
        raise SetupError(
            "Файл доступа уже настроен другим способом. "
            "Для отдельной пробы укажите другой файл и настройки чтения."
        ) from None
    return values


def connect(session, client, path, *, reauthorize):
    from google.auth.exceptions import GoogleAuthError, RefreshError
    from google.auth.transport.requests import Request
    from google.oauth2.credentials import Credentials
    from google_auth_oauthlib.flow import InstalledAppFlow, WSGITimeoutError
    from oauthlib.oauth2 import OAuth2Error
    from requests import RequestException

    saved = saved_credentials(path, client)
    previous_account = saved["IWE_GOOGLE_CALENDAR_ACCOUNT"] if saved else None
    refresh_token = saved["GOOGLE_REFRESH_TOKEN"] if saved else None
    sign_in = not refresh_token or reauthorize
    try:
        if not sign_in:
            credentials = Credentials(
                None,
                refresh_token=refresh_token,
                token_uri=TOKEN_URI,
                client_id=client["client_id"],
                client_secret=client["client_secret"],
                scopes=SCOPES,
            )
            credentials.refresh(Request())
        else:
            flow = InstalledAppFlow.from_client_config(
                {"installed": client}, scopes=SCOPES, autogenerate_code_verifier=True
            )
            credentials = flow.run_local_server(
                host="127.0.0.1",
                port=0,
                timeout_seconds=600,
                access_type="offline",
                prompt="consent",
                authorization_prompt_message="Откройте ссылку входа Google: {url}",
                success_message="Вход завершён. Вернитесь в терминал.",
            )
    except WSGITimeoutError:
        raise SetupError(
            "Время ожидания входа истекло. Запустите настройку снова и подтвердите доступ в Google."
        ) from None
    except RefreshError:
        raise SetupError(
            "Google не продлил доступ. Повторите команду с --reauthorize и войдите в тот же аккаунт."
        ) from None
    except (
        GoogleAuthError,
        OAuth2Error,
        RequestException,
        OSError,
        Warning,
    ):
        raise SetupError("Не удалось получить доступ к календарям Google.") from None
    if not credentials.token or not credentials.refresh_token:
        raise SetupError("Google не выдал доступ для последующего чтения календаря.")
    if set(credentials.granted_scopes or credentials.scopes or ()) != set(SCOPES):
        raise SetupError(
            "Google выдал другой набор прав. Проверьте согласие на экране входа."
        )
    primary = request(
        session, credentials.token, "GET", "/users/me/calendarList/primary"
    )
    account = hashlib.sha256(calendar_id(primary.get("id")).encode()).hexdigest()
    if previous_account is not None and account != previous_account:
        raise SetupError("Вы вошли в другой аккаунт Google. Войдите в прежний аккаунт.")
    values = (
        credentials.refresh_token,
        client["client_id"],
        client["client_secret"],
        account,
    )
    if any(not value or any(ch.isspace() for ch in value) for value in values):
        raise SetupError("Google вернул данные доступа в неожиданном формате.")
    return credentials.token, dict(zip(CREDENTIALS_KEYS, values)), previous_account


def save_connection(path, values, ids, *, create):
    # Publish selection and access in one write. Older readers cannot use these
    # credentials because they only recognise the unscoped GOOGLE_* fields.
    fields = {field: values[key] for key, field in SETUP_FIELDS.items()}
    fields[SETUP_IDS] = json.dumps(ids)
    lines = [f"{key}={shlex.quote(value)}" for key, value in fields.items()]
    content = "\n".join([CREDENTIALS_HEADER, *lines, ""])
    if not create and path.read_text(encoding="utf-8") == content:
        return
    atomic_write(path, lambda stream: stream.write(content), create=create)


def request(session, token, method, path, **options):
    from requests import RequestException

    uncertain = "Создание не подтверждено. Повторите настройку для сверки с Google."
    try:
        response = session.request(
            method,
            API + path,
            headers={"Authorization": f"Bearer {token}"},
            timeout=20,
            allow_redirects=False,
            **options,
        )
    except RequestException:
        if method == "POST":
            raise UnconfirmedCreation(uncertain) from None
        raise SetupError("Google не ответил на запрос календарей.") from None
    if not 200 <= response.status_code < 300:
        if method == "POST" and (
            not 400 <= response.status_code < 500 or response.status_code in (408, 429)
        ):
            raise UnconfirmedCreation(uncertain)
        raise SetupError(
            f"Google отклонил запрос календарей (код {response.status_code})."
        )
    try:
        data = response.json()
    except ValueError:
        if method == "POST":
            raise UnconfirmedCreation(uncertain) from None
        raise SetupError("Google вернул нечитаемый список календарей.") from None
    if not isinstance(data, dict):
        if method == "POST":
            raise UnconfirmedCreation(uncertain)
        raise SetupError("Google вернул неожиданный ответ на запрос календарей.")
    return data


def list_calendars(session, token):
    params = {"showHidden": "true", "maxResults": 250}
    seen = set()
    while True:
        page = request(session, token, "GET", "/users/me/calendarList", params=params)
        items = page.get("items", [])
        if not isinstance(items, list) or not all(
            isinstance(item, dict) for item in items
        ):
            raise SetupError("Google вернул неполный список календарей.")
        yield from items
        next_page = page.get("nextPageToken")
        if not next_page:
            return
        if not isinstance(next_page, str) or next_page in seen:
            raise SetupError(
                "Google вернул неправильный указатель страницы календарей."
            )
        seen.add(next_page)
        params["pageToken"] = next_page


def calendar_id(value):
    if (
        not isinstance(value, str)
        or not value
        or not value.isprintable()
        or any(ch.isspace() for ch in value)
    ):
        raise SetupError("Google не подтвердил идентификатор календаря.")
    return value


def create_calendar(session, token, name, pending, account):
    record = json.dumps({"account": account, "name": name})
    atomic_write(
        pending,
        lambda stream: stream.write(f"{PENDING_HEADER}\n{record}\n"),
        create=True,
    )
    try:
        result = request(session, token, "POST", "/calendars", json={"summary": name})
    except UnconfirmedCreation:
        raise
    except SetupError:
        pending.unlink()
        raise
    confirmed_id = calendar_id(result.get("id"))
    pending.unlink()
    return confirmed_id


def pending_calendar(path, account, *, has_saved_access):
    try:
        record = path.read_text(encoding="utf-8").strip()
    except FileNotFoundError:
        return ""
    header, separator, payload = record.partition("\n")
    # Older setups saved access before attempting creation and wrote just its name.
    if not separator and header != PENDING_HEADER and has_saved_access and record:
        return record
    try:
        if header != PENDING_HEADER:
            raise ValueError
        data = json.loads(payload)
        previous_account = data["account"]
        name = data["name"]
        if (
            not isinstance(previous_account, str)
            or not previous_account
            or not isinstance(name, str)
            or not name
        ):
            raise ValueError
    except (KeyError, TypeError, ValueError):
        raise SetupError(
            "Не удалось подтвердить аккаунт незавершённой настройки. Проверьте прежний аккаунт и календарь."
        ) from None
    if previous_account != account:
        raise SetupError(
            "Создание календаря началось в другом аккаунте Google. Повторите вход в тот же аккаунт."
        )
    return name


def ensure_calendars(
    session, token, names, pending, retry_unconfirmed, *, account, saved_account
):
    unfinished = pending_calendar(
        pending,
        account,
        has_saved_access=bool(saved_account and saved_account == account),
    )
    existing = {name: {} for name in names}
    if unfinished:
        existing.setdefault(unfinished, {})
    for row in list_calendars(session, token):
        title = row.get("summary")
        if isinstance(title, str):
            name = unicodedata.normalize("NFC", title)
            if name in existing:
                existing[name][calendar_id(row.get("id"))] = row

    selection = {}
    for name, matches in existing.items():
        if len(matches) > 1:
            raise SetupError(
                f"В Google несколько календарей с названием {name!r}. Выберите другое."
            )
        if matches:
            (match,) = matches.values()
            if match.get("primary") or match.get("accessRole") != "owner":
                raise SetupError(
                    f"Название {name!r} уже занято. Выберите имя для своего календаря."
                )
            selection[name] = calendar_id(match.get("id"))

    if unfinished:
        if unfinished not in selection and not retry_unconfirmed:
            raise SetupError(
                f"Google пока не показал календарь {unfinished!r} после прошлого запроса. "
                "Если вы сверили Google и календаря там нет, повторите с --retry-unconfirmed."
            )
        pending.unlink()
    for name in names:
        if name not in selection:
            selection[name] = create_calendar(session, token, name, pending, account)
    return [(name, selection[name]) for name in names]


def read_config(path, yaml):
    from ruamel.yaml.error import YAMLError

    if path.exists():
        try:
            config = yaml.load(path)
        except YAMLError:
            raise SetupError("Не удалось прочитать YAML настроек календаря.") from None
        if config is None:
            config = {}
    else:
        config = {}
    if not isinstance(config, dict):
        raise SetupError("Настройки чтения календарей должны содержать разделы YAML.")
    section = config if "calendar_ids" in config else config.setdefault("day_open", {})
    if not isinstance(section, dict):
        raise SetupError("Раздел day_open настроек календаря должен содержать поля.")
    current = section.get("calendar_ids")
    if current is not None and (
        not isinstance(current, list)
        or not all(isinstance(item, str) and item for item in current)
    ):
        raise SetupError("Поле calendar_ids должно содержать список идентификаторов.")
    return config, section


def save_selection(path, yaml, ids):
    config, section = read_config(path, yaml)
    current = section.get("calendar_ids")
    if ids != current:
        section["calendar_ids"] = ids
        atomic_write(path, lambda stream: yaml.dump(config, stream))


def bind_setup_account(path, account):
    """Keep the original account across all attempts to complete setup."""
    try:
        original_account = path.read_text(encoding="utf-8").strip()
    except FileNotFoundError:
        atomic_write(path, lambda stream: stream.write(account + "\n"), create=True)
        return
    if original_account != account:
        raise SetupError(
            "Настройка началась в другом аккаунте Google. Повторите вход в тот же аккаунт."
        )


def setup(args):
    import requests
    from ruamel.yaml import YAML

    names = list(
        dict.fromkeys(
            unicodedata.normalize("NFC", name.strip()) for name in args.calendar
        )
    )
    if any(not name or not name.isprintable() for name in names):
        raise SetupError(
            "Укажите непустое название без управляющих символов для каждого календаря."
        )
    client = read_client(args.client_secrets)
    yaml = YAML()
    config = args.config.resolve()
    credentials = args.credentials_file.absolute()
    if len({config, credentials.resolve(), args.client_secrets.resolve()}) != 3:
        raise SetupError(
            "Укажите отдельные файлы клиента Google, доступа и настроек чтения."
        )
    credentials.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
    if credentials.parent.stat().st_mode & 0o022:
        raise SetupError(
            "Папка доступа к календарю открыта для записи другим пользователям."
        )
    config.parent.mkdir(parents=True, exist_ok=True)
    lock_path = credentials.with_name(f".{credentials.name}.setup-lock")
    setup_account_path = credentials.with_name(f".{credentials.name}.setup-account")
    pending_path = credentials.with_name(f".{credentials.name}.pending-calendar")
    with lock_path.open("a") as lock, requests.Session() as session:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        read_config(config, yaml)
        token, values, saved_account = connect(
            session, client, credentials, reauthorize=args.reauthorize
        )
        account = values["IWE_GOOGLE_CALENDAR_ACCOUNT"]
        bind_setup_account(setup_account_path, account)
        selection = ensure_calendars(
            session,
            token,
            names,
            pending_path,
            args.retry_unconfirmed,
            account=account,
            saved_account=saved_account,
        )
        if args.include_primary:
            selection.insert(0, ("Основной календарь", "primary"))
        ids = list(dict.fromkeys(item[1] for item in selection))
        with config.with_name(f".{config.name}.calendar-lock").open("a") as config_lock:
            fcntl.flock(config_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            save_selection(config, yaml, ids)
            save_connection(credentials, values, ids, create=saved_account is None)
            setup_account_path.unlink()
    for name, _ in selection:
        print(f"Календарь «{name}» доступен для чтения в IWE.")


def main():
    root = Path(os.environ.get("IWE_ROOT") or Path.home() / "IWE")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client-secrets", type=Path, required=True)
    parser.add_argument("--calendar", action="append", default=[], metavar="NAME")
    parser.add_argument(
        "--include-primary", action="store_true", help="Читать основной календарь"
    )
    parser.add_argument(
        "--reauthorize",
        action="store_true",
        help="Заново войти в тот же аккаунт Google",
    )
    parser.add_argument(
        "--retry-unconfirmed",
        action="store_true",
        help="Повторить неподтверждённое создание после того, как вы проверили календарь в Google",
    )
    parser.add_argument(
        "--config", type=Path, default=root / ".iwe-runtime/day-rhythm-config.yaml"
    )
    parser.add_argument(
        "--credentials-file",
        type=Path,
        default=os.environ.get("IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE")
        or Path.home() / ".secrets/google-calendar",
    )
    args = parser.parse_args()
    if not args.calendar and not args.include_primary:
        parser.error(
            "Укажите хотя бы один календарь через --calendar или --include-primary."
        )
    try:
        setup(args)
    except SetupError as exc:
        parser.exit(1, f"{exc}\n")
    except ModuleNotFoundError:
        parser.exit(
            1,
            "Установите зависимости в окружение Python: "
            'python3 -m pip install "google-auth-oauthlib>=1.6,<2" "ruamel.yaml>=0.18,<0.19".\n',
        )
    except BlockingIOError:
        parser.exit(1, "Настройка этого файла доступа уже выполняется.\n")
    except (OSError, ValueError):
        parser.exit(1, "Не удалось прочитать или сохранить настройки календаря.\n")


if __name__ == "__main__":
    main()
