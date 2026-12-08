"""Hostname Airflow records for each component (core.hostname_callable).

With the LocalExecutor, task logs stay on the Scheduler service and the API server fetches them
from its log server on port 8793 (the Triggerer's on 8794). The container hostname is a random id
nothing else can resolve, so record the service's Railway private domain instead.
"""
import os


def hostname() -> str:
    name = os.environ.get("RAILWAY_PRIVATE_DOMAIN", "").strip()
    if name:
        return name
    from airflow.utils.net import getfqdn

    return getfqdn()
