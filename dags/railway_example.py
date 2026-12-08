"""A small DAG that shows the template's pieces working together.

A Bash task and a Python task run on the Scheduler (LocalExecutor), a deferrable sensor waits on
the Triggerer, and every task's log is readable in the UI. Trigger it from the DAGs page. Set
AIRFLOW_EXAMPLE_DAG=false on the Airflow service to hide it.
"""
from datetime import datetime, timedelta

from airflow.providers.standard.operators.bash import BashOperator
from airflow.providers.standard.sensors.time_delta import TimeDeltaSensor
from airflow.sdk import dag, task


@dag(
    dag_id="railway_example",
    schedule=None,
    start_date=datetime(2026, 1, 1),
    catchup=False,
    tags=["example", "railway"],
    doc_md=__doc__,
)
def railway_example():
    hello = BashOperator(task_id="hello", bash_command='echo "Hello from $(hostname) at $(date -u)"')

    wait = TimeDeltaSensor(task_id="wait_on_triggerer", delta=timedelta(seconds=15), deferrable=True)

    @task
    def summarize(**context):
        run = context["dag_run"]
        print(f"Run {run.run_id} of {run.dag_id} finished its wait; logical date {context['logical_date']}")
        return {"run_id": run.run_id}

    hello >> wait >> summarize()


railway_example()
