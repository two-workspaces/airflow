"""Template test: a DAG pulled from git (DAGS_GIT_REPO) that reads a Variable and a Connection.

Used to check the git DAG bundle and that secrets saved in the UI decrypt on the Scheduler.
Not part of the image.
"""
from datetime import datetime

from airflow.sdk import BaseHook, Variable, dag, task


@dag(dag_id="railway_git_check", schedule=None, start_date=datetime(2026, 1, 1), catchup=False, tags=["test"])
def railway_git_check():
    @task
    def read_secrets():
        value = Variable.get("railway_test", default="(unset)")
        conn = BaseHook.get_connection("railway_pg")
        print(f"variable={value} conn_host={conn.host} password_ok={conn.password == 's3cret-pw'}")
        assert conn.password == "s3cret-pw"

    read_secrets()


railway_git_check()
