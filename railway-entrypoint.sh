#!/usr/bin/env bash
# Railway entrypoint for Apache Airflow. One image, four services: AIRFLOW_ROLE says which
# component this service runs.
#  - api-server: migrates the database, creates the first admin (first boot only), then opens
#    the public port. The UI, the REST API and the Execution API that task workers call.
#  - scheduler: schedules runs and executes tasks (LocalExecutor); serves task logs on 8793.
#  - dag-processor: parses DAG files from the bundles (the image's dags folder, plus a git repo).
#  - triggerer: runs deferred tasks; serves their logs on 8794.
# Bad variables or too little memory give a page (api-server) or a log line and an idle process
# (the others) instead of a crash loop.
set -u
ROLE="${AIRFLOW_ROLE:-api-server}"
HERE=/opt/airflow/railway

# Root only for the logs volume (Railway mounts volumes as root), then drop to airflow.
if [ "$(id -u)" = 0 ]; then
	mkdir -p /opt/airflow/logs
	chown 50000:0 /opt/airflow/logs 2>/dev/null
	[ "$(stat -c %u /opt/airflow/logs/. 2>/dev/null)" = 50000 ] || chown -R 50000:0 /opt/airflow/logs
	exec setpriv --reuid=50000 --regid=0 --clear-groups env HOME=/home/airflow USER=airflow "$0" "$@"
fi

notice() {
	echo "railway: $1" >&2
	if [ "$ROLE" = api-server ]; then
		exec python3 "$HERE/railway-notice.py" "$1"
	fi
	echo "railway: this service stays idle until that is fixed." >&2
	exec sleep infinity
}

case "$ROLE" in
	api-server | scheduler | dag-processor | triggerer) ;;
	*) ROLE=api-server; notice "AIRFLOW_ROLE must be api-server, scheduler, dag-processor or triggerer (got '${AIRFLOW_ROLE}')." ;;
esac

# --- variables -------------------------------------------------------------------------
[[ "${DATABASE_URL:-}" =~ ^postgres(ql)?://[^:/@]+:[^@]*@[^/]+/[^/?]+ ]] \
	|| notice "DATABASE_URL must be the bundled Postgres URL (postgresql://user:password@host:5432/db). The template wires it to \${{Postgres.DATABASE_URL}}; restore it."
for v in AIRFLOW_SECRET_KEY AIRFLOW_JWT_SECRET; do
	[ "$(printf %s "${!v:-}" | wc -c)" -ge 32 ] \
		|| notice "$v must be at least 32 characters and the same on all four Airflow services (they reference the Airflow service's value)."
done
if [ -z "${AIRFLOW__CORE__FERNET_KEY:-}" ]; then
	[[ "${AIRFLOW_FERNET_SEED:-}" =~ ^[0-9a-fA-F]{64}$ ]] \
		|| notice "AIRFLOW_FERNET_SEED must be 64 hexadecimal characters (it encrypts saved connection passwords and variables; never change it once set)."
	AIRFLOW__CORE__FERNET_KEY=$(python3 -c 'import base64,os,sys;sys.stdout.write(base64.urlsafe_b64encode(bytes.fromhex(os.environ["AIRFLOW_FERNET_SEED"])).decode())')
fi
export AIRFLOW__CORE__FERNET_KEY
[[ "${AIRFLOW_API_HOST:-}" =~ ^[A-Za-z0-9.-]+$ ]] && [[ "${AIRFLOW_API_PORT:-}" =~ ^[0-9]+$ ]] \
	|| notice "AIRFLOW_API_HOST and AIRFLOW_API_PORT must point at the Airflow service's private domain and port (the template wires them); restore them."
if [ -n "${DAGS_GIT_REPO:-}" ] && ! [[ "$DAGS_GIT_REPO" =~ ^https://[^[:space:]]+$ ]]; then
	notice "DAGS_GIT_REPO must be an https:// clone URL (e.g. https://github.com/you/dags.git); for a private repo set DAGS_GIT_TOKEN too. Leave it empty to use only the image's dags folder."
fi
if [ "$ROLE" = api-server ]; then
	[[ "${AIRFLOW_ADMIN_USERNAME:-}" =~ ^[A-Za-z0-9._@-]{1,64}$ ]] \
		|| notice "AIRFLOW_ADMIN_USERNAME must be 1-64 letters, digits or . _ @ - (the first admin's login)."
	[ "$(printf %s "${AIRFLOW_ADMIN_PASSWORD:-}" | wc -c)" -ge 12 ] \
		|| notice "AIRFLOW_ADMIN_PASSWORD must be at least 12 characters."
	[[ "${AIRFLOW_ADMIN_EMAIL:-}" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] \
		|| notice "AIRFLOW_ADMIN_EMAIL must be an email address."
fi

# --- memory ----------------------------------------------------------------------------
# Measured on Railway (12-08) with page cache: API server 0.28-0.38 GB, Scheduler 0.26-0.48 GB
# (2-4 task slots), DAG Processor and Triggerer 0.24-0.30 GB; all ran a 30-run load at 0.5 GB.
case "$ROLE" in
	api-server | scheduler) min_mb=450 ;;
	*) min_mb=300 ;;
esac
min_mb="${MIN_MEMORY_MB:-$min_mb}"
mem_mb=0
if [ -r /sys/fs/cgroup/memory.max ] && [[ "$(cat /sys/fs/cgroup/memory.max)" =~ ^[0-9]+$ ]]; then
	mem_mb=$(( $(cat /sys/fs/cgroup/memory.max) / 1048576 ))
fi
if [ "$mem_mb" -gt 0 ] && [ "${MEMORY_CHECK:-true}" != false ] && [ "$mem_mb" -lt "$min_mb" ]; then
	notice "The Airflow $ROLE needs at least $min_mb MB of memory and this service has $mem_mb MB. Raise the memory limit in the service's Settings, or set MEMORY_CHECK=false to try anyway."
fi
echo "railway: role $ROLE, ${mem_mb:-unlimited} MB memory limit"

# --- Airflow settings from Railway variables --------------------------------------------
# TCP keepalives and a user timeout: when Postgres is redeployed its old address just vanishes,
# and without them a component waits on a dead connection for many minutes instead of reconnecting.
db_opts="keepalives=1&keepalives_idle=20&keepalives_interval=5&keepalives_count=3&tcp_user_timeout=30000&connect_timeout=10"
case "$DATABASE_URL" in *\?*) db_url="$DATABASE_URL&$db_opts" ;; *) db_url="$DATABASE_URL?$db_opts" ;; esac
export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN="postgresql+psycopg2://${db_url#*://}"
export AIRFLOW__API__SECRET_KEY="$AIRFLOW_SECRET_KEY"
export AIRFLOW__API_AUTH__JWT_SECRET="$AIRFLOW_JWT_SECRET"
export AIRFLOW__CORE__EXECUTION_API_SERVER_URL="http://${AIRFLOW_API_HOST}:${AIRFLOW_API_PORT}/execution/"
[ -n "${AIRFLOW_BASE_URL:-}" ] && export AIRFLOW__API__BASE_URL="$AIRFLOW_BASE_URL"
[ "${AIRFLOW_EXAMPLE_DAG:-true}" = false ] && export AIRFLOW__CORE__DAGS_FOLDER=/opt/airflow/dags-empty
eval "$(python3 "$HERE/railway-bundles.py")" || notice "Could not build the DAG bundle list from the DAGS_GIT_* variables (see the deploy logs)."
if [ "$ROLE" = scheduler ] && [ -z "${AIRFLOW__CORE__PARALLELISM:-}" ]; then
	# The LocalExecutor starts one worker process per slot up front, and a running task adds a
	# supervisor and a task process. Size the slots to the memory, at most 8 unless set.
	par=8
	if [ "$mem_mb" -gt 0 ]; then
		par=$(( (mem_mb - 350) / 150 )); [ "$par" -lt 2 ] && par=2; [ "$par" -gt 8 ] && par=8
	fi
	export AIRFLOW__CORE__PARALLELISM="$par"
	echo "railway: running up to $par tasks at once (set AIRFLOW__CORE__PARALLELISM to change)"
fi

db_host="${DATABASE_URL#*@}"; db_host="${db_host%%/*}"; db_port="${db_host##*:}"; db_host="${db_host%:*}"
[ "$db_port" = "$db_host" ] && db_port=5432
ok=
for _ in $(seq 1 150); do
	pg_isready -q -h "$db_host" -p "$db_port" -t 2 && { ok=1; break; }
	sleep 2
done
[ -n "$ok" ] || notice "Postgres at $db_host:$db_port did not answer within 5 minutes. Check that the Postgres service is running, then redeploy."

# --- run the component ---------------------------------------------------------------
case "$ROLE" in
api-server)
	echo "railway: migrating the database"
	airflow db migrate || notice "airflow db migrate failed (see the deploy logs). Usually DATABASE_URL doesn't match the Postgres service; fix it and redeploy."
	users=$(psql "$DATABASE_URL" -tAc 'SELECT count(*) FROM ab_user' 2>/dev/null)
	if [ "$users" = 0 ]; then
		echo "railway: no users yet, creating the admin $AIRFLOW_ADMIN_USERNAME"
		airflow users create --role Admin --username "$AIRFLOW_ADMIN_USERNAME" --email "$AIRFLOW_ADMIN_EMAIL" \
			--firstname Airflow --lastname Admin --password "$AIRFLOW_ADMIN_PASSWORD" >/dev/null \
			|| notice "Creating the first admin failed (see the deploy logs). Redeploy to try again."
	elif ! [[ "$users" =~ ^[0-9]+$ ]]; then
		notice "Could not read the users table after the migration (see the deploy logs)."
	fi
	# An empty host makes asyncio listen on every interface, IPv4 and IPv6 alike; "::" alone
	# gives an IPv6-only socket, which Railway's healthcheck never reaches.
	exec airflow api-server --host "" --port "${PORT:-8080}" --proxy-headers
	;;
*)
	echo "railway: waiting for the Airflow service to finish migrating the database"
	airflow db check-migrations --migration-wait-timeout 1200 \
		|| notice "The database is not migrated yet after 20 minutes. Check the Airflow service's deploy logs, then redeploy this service."
	if [ "$ROLE" = scheduler ]; then
		days="${LOG_RETENTION_DAYS:-30}"
		if [[ "$days" =~ ^[0-9]+$ ]] && [ "$days" -gt 0 ]; then
			( while :; do
				find /opt/airflow/logs -type f -mtime "+$days" -delete 2>/dev/null
				find /opt/airflow/logs -mindepth 1 -type d -empty -delete 2>/dev/null
				sleep 21600
			done ) &
		fi
	fi
	exec airflow "$ROLE"
	;;
esac
