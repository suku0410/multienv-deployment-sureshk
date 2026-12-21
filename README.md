# Multi-Environment Ticket Management App – Docker Deployment

This project deploys the provided ticket management application with Docker. It has **two Flask backends** (development and production), each with its own MongoDB database, and a **React frontend** that connects to both.

| Service | Tech | Container | Port | What it does |
|---|---|---|---|---|
| `frontend` | React (Create React App) served by nginx | `frontend` | **3000** | Home page plus `/dev` and `/prod` ticket pages. Forwards API calls to the backends |
| `backend-dev` | Flask dev server, debug on | `backend-dev` | **3001** | Development ticket app (web UI + `/api/tickets`) |
| `backend-prod` | Flask on Gunicorn, non-root | `backend-prod` | **3002** | Production ticket app (web UI + `/api/tickets`) |
| `mongo` | MongoDB 7 | `mongo` | 27017 (internal only) | Stores tickets in separate `tickets_dev` and `tickets_prod` databases |

---

## Table of contents
1. [Quick start](#1-quick-start)
2. [Architecture](#2-architecture)
3. [Prerequisites and dependencies](#3-prerequisites-and-dependencies)
4. [Infrastructure setup (EC2)](#4-infrastructure-setup-ec2)
5. [Install Docker and Docker Compose](#5-install-docker-and-docker-compose)
6. [Step-by-step deployment](#6-step-by-step-deployment)
7. [Access URLs and ports](#7-access-urls-and-ports)
8. [Docker configuration explained](#8-docker-configuration-explained)
9. [Environment variables](#9-environment-variables)
10. [Changes made to the provided code](#10-changes-made-to-the-provided-code)
11. [Testing and verification](#11-testing-and-verification)
12. [Screenshots and evidence](#12-screenshots-and-evidence)
13. [Troubleshooting](#13-troubleshooting)
14. [Assumptions](#14-assumptions)

---

## 1. Quick start

```bash
git clone https://github.com/suku0410/multienv-deployment-sureshk.git
cd multienv-deployment-sureshk
docker compose up -d --build
docker ps                      # 4 containers, backends and frontend "healthy"
./scripts/verify.sh            # automated checks
```
Then open `http://<IP>:3000`, `http://<IP>:3000/dev` and `http://<IP>:3000/prod`.

**Live deployment:** http://100.26.253.10:3000 · http://100.26.253.10:3000/dev · http://100.26.253.10:3000/prod

---

## 2. Architecture

```
                         Browser
                            │  http://<IP>:3000  (/, /dev, /prod)
                            ▼
             ┌────────────────────────────────┐
             │ frontend (nginx :3000)         │
             │  serves the React build        │
             │  /api/dev/*  → backend-dev     │
             │  /api/prod/* → backend-prod    │
             └──────────┬──────────┬──────────┘
   Docker network:      │          │
   multienv-net         ▼          ▼
         ┌──────────────────┐  ┌──────────────────┐
  :3001  │ backend-dev      │  │ backend-prod     │  :3002
         │ Flask debug      │  │ Gunicorn         │
         └────────┬─────────┘  └────────┬─────────┘
                  │ tickets_dev         │ tickets_prod
                  ▼                     ▼
              ┌─────────────────────────────┐
              │ mongo :27017 (not published)│  volume: multienv-mongo-data
              └─────────────────────────────┘
```

**Why does nginx forward the API calls?** React runs in the visitor's *browser*, not inside Docker. The original code called `http://localhost:3001`, and in a browser `localhost` means the visitor's own computer, so it can't work on a server. The React app now calls relative paths (`/api/dev/...`, `/api/prod/...`) on port 3000. nginx forwards them over the Docker network to `backend-dev:3001` and `backend-prod:3002`. This means:
- no IP address is built into the app, so the same image works on localhost and on EC2;
- there are no CORS problems.

---

## 3. Prerequisites and dependencies

**On the host:**

| Requirement | Version | Check |
|---|---|---|
| Docker Engine | 24 or newer | `docker --version` |
| Docker Compose plugin | v2 | `docker compose version` |
| Git | any | `git --version` |
| RAM | 2 GB or more | the React build needs memory |
| Free ports | 3000, 3001, 3002 | |

Python, Node.js and MongoDB are **not** installed on the host. They run inside containers.

**Inside the containers:**

| Service | Base image | Dependencies |
|---|---|---|
| backend-dev | `python:3.12-slim` | flask, flask-pymongo, pymongo, flask-cors, python-dotenv |
| backend-prod | `python:3.12-slim` | the same, plus gunicorn |
| frontend | `node:20-alpine` (build), `nginx:1.27-alpine` (run) | react, react-dom, react-router-dom, axios, react-scripts |
| mongo | `mongo:7` | none |

---

## 4. Infrastructure setup (EC2)

A single EC2 instance runs all four containers. Skip this section if you deploy on your own machine.

### 4.1 Launch the instance
**EC2 → Launch instance**:

| Setting | Value |
|---|---|
| Name | `multienv-deployment` |
| AMI | Ubuntu Server 24.04 LTS (64-bit x86) |
| Instance type | `t3.small` (2 GB). On `t2.micro`, add swap first (see Troubleshooting) |
| Key pair | new RSA key, `.pem` format, e.g. `multienv-key.pem` |
| Storage | 15 GB gp3 |
| Network | default VPC, **Auto-assign public IP: Enable** |

### 4.2 Security group `multienv-sg`

| Type | Protocol | Port | Source | Purpose |
|---|---|---|---|---|
| SSH | TCP | 22 | My IP | Admin access |
| Custom TCP | TCP | 3000 | 0.0.0.0/0 | Frontend |
| Custom TCP | TCP | 3001 | 0.0.0.0/0 | Dev backend |
| Custom TCP | TCP | 3002 | 0.0.0.0/0 | Prod backend |

MongoDB port 27017 is **not** opened: only the backend containers can reach it.

### 4.3 Connect
Use **EC2 → Connect → EC2 Instance Connect**, or from your computer:
```bash
chmod 400 multienv-key.pem
ssh -i multienv-key.pem ubuntu@<EC2-PUBLIC-IP>
```

### 4.4 Environment specification (this deployment)

| Item | Value |
|---|---|
| Cloud / region | AWS, us-east-1 (N. Virginia), subnet in us-east-1e |
| Instance | `t2.small` (1 vCPU, 2 GB RAM), Ubuntu 24.04 LTS, name `multienv-server` |
| Public IP | `100.26.253.10` |
| VPC | `multienv-vpc`, CIDR `10.0.0.0/16` (custom VPC, not the default) |
| Subnet | `multienv-subnet` (public) |
| Route table | `multienv-rt`: `10.0.0.0/16 → local`, `0.0.0.0/0 → multienv-gwt` |
| Internet gateway | `multienv-gwt`, attached to `multienv-vpc` |
| Security group | Inbound 22, 3000, 3001, 3002 |
| Containers | `mongo`, `backend-dev`, `backend-prod`, `frontend` on network `multienv-net` |

---

## 5. Install Docker and Docker Compose

On Ubuntu (EC2 or local):
```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl git
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
newgrp docker

docker --version
docker compose version
docker run --rm hello-world
```
On Windows or macOS, install **Docker Desktop**, which includes Compose.

---

## 6. Step-by-step deployment

```bash
# 1. Get the code
git clone https://github.com/suku0410/multienv-deployment-sureshk.git
cd multienv-deployment-sureshk

# 2. Build the images and start all containers (first run takes 3-6 minutes)
docker compose up -d --build

# 3. Follow startup logs (Ctrl+C stops following; containers keep running)
docker compose logs -f

# 4. Check status: all 4 containers Up; backends and frontend "(healthy)"
docker ps

# 5. Run the automated checks
chmod +x scripts/verify.sh
./scripts/verify.sh localhost
```

**Startup order:** `mongo` starts first. The backends wait until MongoDB answers its health check, and the frontend waits until both backends are healthy. On the very first start, `mongo-init/init.js` adds a few sample tickets to each database.

**Stop and clean up:**
```bash
docker compose stop          # stop containers
docker compose start         # start them again
docker compose down          # remove containers and network (data kept)
docker compose down -v       # also delete the MongoDB data
```

---

## 7. Access URLs and ports

Replace `<IP>` with `localhost` or the EC2 public IP.

| What | URL |
|---|---|
| **Frontend home** | `http://<IP>:3000` |
| **Development environment** | `http://<IP>:3000/dev` |
| **Production environment** | `http://<IP>:3000/prod` |
| Dev backend web UI (add / complete / delete tickets) | `http://<IP>:3001` |
| Dev backend API | `http://<IP>:3001/api/tickets` |
| Prod backend web UI | `http://<IP>:3002` |
| Prod backend API | `http://<IP>:3002/api/tickets` |
| Dev API through the frontend | `http://<IP>:3000/api/dev/api/tickets` |
| Prod API through the frontend | `http://<IP>:3000/api/prod/api/tickets` |

| Host port | Container | Container port |
|---|---|---|
| 3000 | frontend (nginx) | 3000 |
| 3001 | backend-dev (Flask) | 3001 |
| 3002 | backend-prod (Gunicorn) | 3002 |
| none | mongo | 27017 (internal network only) |

---

## 8. Docker configuration explained

**`backend/dev/Dockerfile`:** uses `python:3.12-slim`, installs `requirements.txt`, copies the app and templates, and runs `python app.py`. That's Flask's development server with `debug=True` on port 3001.

**`backend/prod/Dockerfile`:** same base, but runs the app with **Gunicorn** (`--workers 2`, port 3002), a production-grade server, as the non-root user `appuser`. Flask's debug server is never used in production.

**`frontend/Dockerfile`** is multi-stage:
1. `node:20-alpine` runs `npm install` and `npm run build`. The API paths are passed as build args (`REACT_APP_DEV_API_URL=/api/dev`, `REACT_APP_PROD_API_URL=/api/prod`).
2. `nginx:1.27-alpine` serves only the finished build on port 3000, so the final image contains no Node.js.
   - `nginx/default.conf.template` gets `DEV_BACKEND_URL` and `PROD_BACKEND_URL` filled in when the container starts.
   - `try_files ... /index.html` makes `/dev` and `/prod` work when opened directly or refreshed.

**`docker-compose.yml`:**
- one bridge network `multienv-net`, where containers reach each other by service name;
- a `mongo` service with a named volume `multienv-mongo-data`, plus a seed script;
- `env_file` for each backend's `.env`;
- health checks with `depends_on: condition: service_healthy`;
- `restart: unless-stopped`.

---

## 9. Environment variables

**`backend/dev/.env`**

| Variable | Value | Purpose |
|---|---|---|
| `PORT` | `3001` | Port of the dev backend |
| `FLASK_ENV` / `FLASK_DEBUG` | `development` / `1` | Development mode |
| `MONGO_URI` | `mongodb://mongo:27017/tickets_dev` | Dev database (`mongo` = container name) |

**`backend/prod/.env`**

| Variable | Value | Purpose |
|---|---|---|
| `PORT` | `3002` | Gunicorn bind port |
| `FLASK_ENV` / `FLASK_DEBUG` | `production` / `0` | Production mode |
| `GUNICORN_WORKERS` | `2` | Number of worker processes |
| `MONGO_URI` | `mongodb://mongo:27017/tickets_prod` | Prod database, separate from dev |

**Frontend**

| Variable | When used | Value |
|---|---|---|
| `REACT_APP_DEV_API_URL` | build time (`frontend/.env`, compose build arg) | `/api/dev` |
| `REACT_APP_PROD_API_URL` | build time | `/api/prod` |
| `DEV_BACKEND_URL` | run time (nginx) | `http://backend-dev:3001` |
| `PROD_BACKEND_URL` | run time (nginx) | `http://backend-prod:3002` |

Check the values inside the running containers:
```bash
docker exec backend-dev  env | grep -E "PORT|MONGO_URI|FLASK"
docker exec backend-prod env | grep -E "PORT|MONGO_URI|FLASK|GUNICORN"
docker exec frontend     env | grep BACKEND_URL
```

---

## 10. Changes made to the provided code

| File | Change | Reason |
|---|---|---|
| `frontend/src/pages/Tickets.js` | The API URL now comes from `REACT_APP_DEV_API_URL` / `REACT_APP_PROD_API_URL`, falling back to the original `http://localhost:3001` / `3002` | Hard-coded `localhost` only works on the developer's own machine. On EC2 the browser would call the visitor's computer |
| `backend/prod/requirements.txt` | Added `gunicorn` | Production WSGI server |
| New files | Dockerfiles, `.env` files, `docker-compose.yml`, `frontend/nginx/`, `mongo-init/`, `scripts/verify.sh`, `.dockerignore` files | Containerisation |

The backend `app.py` files and templates are unchanged.

---

## 11. Testing and verification

### Automated
```bash
./scripts/verify.sh <IP>
```
It checks:
- that the containers are running and on `multienv-net`;
- every URL on ports 3000, 3001 and 3002;
- the API through the frontend proxy;
- that the frontend can reach both backends by name, and that MongoDB answers;
- the environment variables inside each container.

### Manual
```bash
docker ps
curl http://localhost:3001/api/tickets        # "environment": "Development"
curl http://localhost:3002/api/tickets        # "environment": "Production"
curl http://localhost:3000/api/dev/api/tickets
curl http://localhost:3000/api/prod/api/tickets
docker exec frontend wget -qO- http://backend-dev:3001/api/tickets
docker exec frontend wget -qO- http://backend-prod:3002/api/tickets
docker network inspect multienv-net
docker compose logs --tail 20
```

### In the browser
1. `http://<IP>:3000` shows the home page with links to both environments.
2. `http://<IP>:3000/dev` shows the `[DEV]` sample tickets in Completed and Pending columns.
3. `http://<IP>:3000/prod` shows the `[PROD]` sample tickets.
4. Open `http://<IP>:3001`, add a ticket, then refresh `/dev`. The new ticket appears there but **not** on `/prod`, which shows the environments are isolated.
5. Run `docker stop backend-dev`. `/dev` shows no tickets while `/prod` still works. Run `docker start backend-dev` to recover.

---

## 12. Screenshots and evidence

All screenshots are in `docs/screenshots/`.

### 12.1 EC2 instance
![EC2 instance](docs/screenshots/01-ec2-instance.png)

### 12.2 Security group inbound rules
![Security group](docs/screenshots/02-security-group.png)

### 12.3 Docker and Docker Compose installed
![Docker version](docs/screenshots/03-docker-version.png)

### 12.4 `docker compose up -d --build`
![Compose up](docs/screenshots/04-compose-up.png)

### 12.5 Running containers (`docker ps`)
![docker ps](docs/screenshots/05-docker-ps.png)

### 12.6 Frontend home: `http://100.26.253.10:3000`
![Frontend home](docs/screenshots/06-frontend-home.png)

### 12.7 Development environment: `http://100.26.253.10:3000/dev`
![Dev](docs/screenshots/07-dev.png)

### 12.8 Production environment: `http://100.26.253.10:3000/prod`
![Prod](docs/screenshots/08-prod.png)

### 12.9 Backends accessed directly (ports 3001 and 3002)
![Dev backend](docs/screenshots/09-backends1.png)
![Prod backend](docs/screenshots/09-backends2.png)

### 12.10 Service logs
![Logs 1](docs/screenshots/10-logs1.png)
![Logs 2](docs/screenshots/10-logs2.png)

### 12.11 Network connectivity (Docker network and container-to-container calls)
![Network 1](docs/screenshots/11-network1.png)
![Network 2](docs/screenshots/11-network2.png)

### 12.12 Automated verification: ALL CHECKS PASSED (12/12)
![Verify](docs/screenshots/12-verify.png)

---

## 13. Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| `permission denied ... docker.sock` | User isn't in the docker group | `sudo usermod -aG docker $USER && newgrp docker` |
| `docker-compose: command not found` | Compose v2 is a plugin | Use `docker compose` (with a space) |
| `port is already allocated` | Port in use | `sudo lsof -i :3000`, stop that process |
| Frontend build killed / exit code 137 / instance hangs | Not enough RAM (t2.micro) | Add swap: `sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile` |
| `/dev` or `/prod` page shows no tickets | Backend down, or the database is empty | `docker ps`, `docker compose logs backend-dev`; open `http://<IP>:3000/api/dev/api/tickets` to see the API reply |
| `{"error":"Backend service unavailable"}` | nginx can't reach a backend | `docker compose restart backend-dev`; check `docker network inspect multienv-net` |
| Backend logs show `ServerSelectionTimeoutError` | MongoDB not reachable | `docker compose logs mongo`; check `MONGO_URI` uses host `mongo` |
| Frontend stuck in "Created" | Waiting for unhealthy backends | Fix the backend first; `docker inspect --format '{{json .State.Health}}' backend-prod` |
| Sample tickets don't appear | The seed script only runs on an empty volume | `docker compose down -v && docker compose up -d` |
| Browser can't open `http://<EC2-IP>:3000`, but curl on the server works | Security group | Add the inbound rules for 3000–3002 |
| IP changed after stopping and starting the instance | Normal EC2 behaviour | Use the new IP, or attach an Elastic IP. No rebuild is needed |
| `npm run build` fails with an ESLint `jest/globals` error | Old ESLint config shipped with react-scripts 5 | Already handled: the Dockerfile sets `DISABLE_ESLINT_PLUGIN=true` |

### Issues faced during this deployment

| # | Problem | Cause | Fix applied |
|---|---|---|---|
| 1 | `ssh: connect to host ... port 22: Connection timed out` | The custom VPC's route table `multienv-rt` had only the `10.0.0.0/16 → local` route. There was no route to the internet, so replies never left the VPC. The internet route had been added to a second route table that wasn't associated with the subnet | Added `0.0.0.0/0 → igw-0a6e2149ed46dc9c9 (multienv-gwt)` to `multienv-rt`, the table the subnet uses |
| 2 | SSH still timed out after the route fix | Security group inbound rule for port 22 didn't allow the client's address | Allowed SSH (22) inbound, plus 3000–3002 for the app |
| 3 | Public IP changed (54.209.122.6 → 100.26.253.10) | Auto-assigned public IPs change when an instance is replaced or stopped and started | Used the new IP everywhere. An Elastic IP would keep it fixed |
| 4 | A ticket added on `:3001` didn't show on `:3000/dev` | The React page loads tickets only once, when it opens | Hard refresh (Ctrl+Shift+R). Confirmed the ticket through `/api/dev/api/tickets` |

Debug commands:
```bash
docker compose ps
docker compose logs -f backend-prod
docker exec -it backend-dev sh
docker exec -it mongo mongosh tickets_dev --eval "db.todos.find()"
docker stats --no-stream
```

---

## 14. Assumptions

1. The application code is the one provided by the instructor (`mohanDevOps-arch/MultienvApp`). Only the changes listed in section 10 were made.
2. The provided backends need MongoDB (`MONGO_URI`), so a MongoDB container is included. Dev and prod use **separate databases** on the same MongoDB server.
3. `/dev` and `/prod` are React routes on port 3000. The backends also serve their own Flask web UIs on 3001 and 3002.
4. The URL "Frontend Dashboard: `http://[IP]:300`" in the brief is read as `http://[IP]:3000`.
5. One EC2 instance hosts every container.
6. MongoDB runs without authentication because it is reachable only on the internal Docker network. A real deployment would add credentials or use MongoDB Atlas.
7. Ports 3001 and 3002 are public only so evaluators can test the backends directly.
8. The `.env` files are committed because they contain no secrets.
