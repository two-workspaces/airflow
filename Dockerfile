# Apache Airflow's official image, pinned. One wrapper serves all four Airflow services of the
# template; AIRFLOW_ROLE picks which component a service runs (api-server, scheduler,
# dag-processor, triggerer). The entrypoint maps Railway's variables onto Airflow's settings,
# migrates the database and creates the first admin before the API server opens its port, and
# shows a page that says what to fix instead of crash-looping.
FROM apache/airflow:3.4.0

USER 0
COPY --chmod=0755 railway-entrypoint.sh /opt/airflow/railway/railway-entrypoint.sh
COPY railway-notice.py railway-bundles.py /opt/airflow/railway/
COPY config/railway_net.py /opt/airflow/config/railway_net.py
COPY dags/ /opt/airflow/dags/
RUN mkdir -p /opt/airflow/logs /opt/airflow/dags-empty \
 && chown -R 50000:0 /opt/airflow/logs /opt/airflow/dags /opt/airflow/dags-empty /opt/airflow/config

ENV AIRFLOW__CORE__EXECUTOR=LocalExecutor \
    AIRFLOW__CORE__AUTH_MANAGER=airflow.providers.fab.auth_manager.fab_auth_manager.FabAuthManager \
    AIRFLOW__CORE__HOSTNAME_CALLABLE=railway_net.hostname \
    AIRFLOW__CORE__LOAD_EXAMPLES=false \
    AIRFLOW__API__EXPOSE_CONFIG=False \
    FORWARDED_ALLOW_IPS=* \
    PORT=8080

# Starts as root only to give the logs volume to the airflow user, then drops to it.
ENTRYPOINT ["/usr/bin/dumb-init", "--", "/opt/airflow/railway/railway-entrypoint.sh"]
CMD []
