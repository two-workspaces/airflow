"""Print the dag_bundle_config_list (and git connection) for the Railway variables, as shell exports."""
import json, os, shlex

bundles = [{"name": "dags-folder", "classpath": "airflow.dag_processing.bundles.local.LocalDagBundle", "kwargs": {}}]
repo = os.environ.get("DAGS_GIT_REPO", "").strip()
if repo:
    kwargs = {
        "repo_url": repo,
        "tracking_ref": os.environ.get("DAGS_GIT_BRANCH", "").strip() or "main",
        "refresh_interval": int(os.environ.get("DAGS_GIT_REFRESH_SECONDS", "").strip() or 60),
    }
    subdir = os.environ.get("DAGS_GIT_SUBDIR", "").strip().strip("/")
    if subdir:
        kwargs["subdir"] = subdir
    token = os.environ.get("DAGS_GIT_TOKEN", "").strip()
    if token:
        kwargs["git_conn_id"] = "railway_dags_git"
        conn = {"conn_type": "git", "host": repo, "login": os.environ.get("DAGS_GIT_USER", "").strip() or "x-access-token", "password": token}
        print("export AIRFLOW_CONN_RAILWAY_DAGS_GIT=" + shlex.quote(json.dumps(conn)))
    bundles.append({"name": "git", "classpath": "airflow.providers.git.bundles.git.GitDagBundle", "kwargs": kwargs})
print("export AIRFLOW__DAG_PROCESSOR__DAG_BUNDLE_CONFIG_LIST=" + shlex.quote(json.dumps(bundles)))
