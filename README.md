# Deploy and Host Apache Airflow on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/airflow-server?referralCode=sLjDXb&utm_medium=integration&utm_source=button&utm_campaign=airflow)

[Apache Airflow](https://github.com/apache/airflow) is the open-source platform for writing, scheduling and monitoring data pipelines as Python code: DAGs of tasks with retries, backfills, sensors and hundreds of provider integrations (Postgres, Snowflake, BigQuery, S3, Slack, dbt and more), watched from a web UI. This template runs Airflow 3 from the official image as its separate production components, the API server, the scheduler, the DAG processor and the triggerer, on its own Postgres, with the admin created for you and your DAGs pulled from a git repo.

## About Hosting Apache Airflow

- **The real Airflow 3 layout.** Four services from one pinned official image: **Airflow** (the API server: web UI, REST API and the Execution API that tasks report to), **Scheduler** (schedules runs and executes tasks with the LocalExecutor), **DAG Processor** (parses your DAG files) and **Triggerer** (runs deferred tasks such as async sensors without holding a worker slot), plus **Postgres** for the metadata database.
- **Yours from the first second.** The database is migrated and the first admin is created from `AIRFLOW_ADMIN_USERNAME` and a generated `AIRFLOW_ADMIN_PASSWORD` before the API server opens its port. Login uses Airflow's FAB auth manager (users and roles kept in Postgres); there is no default `admin:admin` and no self-registration.
- **DAGs from git.** Point `DAGS_GIT_REPO` at a repository and every Airflow service pulls it as a versioned DAG bundle each minute: push to the branch and the change shows up. Private repos work with a token.
- **Secrets generated.** The Fernet key that encrypts connection passwords and variables, the API secret key and the JWT secret are generated at deploy and shared by reference between the services.
- **Task logs that survive.** Task logs live on a volume on the Scheduler (the API server reads them over the private network) and are pruned after `LOG_RETENTION_DAYS`.
- **A clear page instead of a crash loop.** If a secret, the admin login or the database URL is malformed, or a service has too little memory, the Airflow service shows a page saying what to fix and the other services wait quietly with the reason in their logs.

## Common Use Cases

- ETL and ELT pipelines that move data between databases, warehouses (Snowflake, BigQuery, Redshift) and object storage
- Scheduling dbt runs, reports and data-quality checks with retries, alerts and backfills
- Orchestrating API calls, ML training and batch jobs as code reviewed in git
- Replacing a crontab of scripts with dependency-aware, observable workflows

## Dependencies for Apache Airflow Hosting

- Postgres (included)

### Deployment Dependencies

- [Apache Airflow on GitHub](https://github.com/apache/airflow)
- [Airflow documentation](https://airflow.apache.org/docs/apache-airflow/stable/index.html)
- [Template source on GitHub](https://github.com/two-workspaces/airflow)

### Implementation Details

**Sign in.** Wait for the first deploy (the Airflow service migrates the database first, a minute or two), open the Airflow service's domain and log in with `AIRFLOW_ADMIN_USERNAME` and `AIRFLOW_ADMIN_PASSWORD` from its **Variables** tab. Change the password under **Security > Users** afterwards; editing the variable later has no effect. For the REST API, get a token with `POST /auth/token` and the same username and password, and send it as `Authorization: Bearer …`.

**Try it.** The template ships a small `railway_example` DAG: a Bash task and a Python task on the Scheduler, and a deferrable sensor on the Triggerer. Unpause and trigger it from the **Dags** page, then open a task to read its log. Set `AIRFLOW_EXAMPLE_DAG=false` to hide it; set `AIRFLOW__CORE__LOAD_EXAMPLES=true` on all four Airflow services for Airflow's own example DAGs.

**Your DAGs.** Put your DAG files in a git repository and set on the **Airflow** service:

- `DAGS_GIT_REPO`: the https clone URL, e.g. `https://github.com/you/dags.git`
- `DAGS_GIT_BRANCH`: branch, tag or commit (default `main`)
- `DAGS_GIT_SUBDIR`: the folder holding the DAGs, if not the repo root
- `DAGS_GIT_TOKEN`: for a private repo, a token with read access to its contents (a GitHub fine-grained token)

The other services reference these variables, so deploy all four when Railway offers the staged changes. Python packages your DAGs import must be in the image: the official image ships the common providers (Postgres, MySQL, Amazon, Google, Azure, Snowflake, Slack, HTTP, SSH, SFTP, Docker client, Kubernetes, git and more); for anything else, eject the template repo and add a `RUN pip install …` line to its Dockerfile.

**Memory and parallelism.** Measured on Railway: the API server uses about 0.3-0.4 GB, the Scheduler 0.3-0.5 GB, the DAG Processor and the Triggerer about 0.25-0.3 GB each, and Postgres 0.1-0.25 GB, so the stack sits at roughly 1.3-1.7 GB in total. Every service fits the 0.5 GB per-service limit of the Free and Trial plans: with 0.5 GB the Scheduler runs 2 tasks at once and handled 30 queued runs without trouble. The Scheduler sizes `AIRFLOW__CORE__PARALLELISM` to its memory limit (2 task slots at 0.5 GB, 4 at 1 GB, at most 8), since each running task adds about 150 MB; set the variable yourself to change it, and give the Scheduler more memory for heavy tasks.

**Connections and variables.** Add them in the UI under **Admin**; their secrets are encrypted with the generated Fernet key. Any `AIRFLOW__SECTION__KEY` variable you set on a service overrides Airflow's configuration there, as in Airflow's own docs; set settings that every component reads on all four services.

**Custom domain.** Add it to the Airflow service, set `AIRFLOW_BASE_URL` to `https://your.domain`, and deploy all four services.

**Upgrades.** The image is pinned to an Airflow release; the template repo moves it forward and the Airflow service runs `airflow db migrate` on boot, so redeploying after an update upgrades the database.

## Why Deploy Apache Airflow on Railway?

Railway is a singular platform to deploy your infrastructure stack. Railway will host your infrastructure so you don't have to deal with configuration, while allowing you to vertically and horizontally scale it.

By deploying Apache Airflow on Railway, you are one step closer to supporting a complete full-stack application with minimal burden. Host your servers, databases, AI agents, and more on Railway.

---

Apache Airflow, Airflow, and the Airflow logo are trademarks of The Apache Software Foundation. This template is a community deployment of the official Apache Airflow image and is not endorsed by or affiliated with the Apache Software Foundation.
