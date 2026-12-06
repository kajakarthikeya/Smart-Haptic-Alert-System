# Smart Haptic Alert System — Backend Core Subsystem

## Overview
The backend subsystem contains the core server, AI sound recognition models, environmental context & decision engines, and REST API services.

---

## Directory Structure
- `app/`
  - `ai/`: Sound recognition AI engine, 2D CNN architecture, audio preprocessing, feature extraction, evaluation metrics.
  - `api/`: FastAPI route controllers (`/api/v1/alert`, `/api/v1/mode`, `/api/v1/health`, etc.).
  - `bluetooth/`: BLE transport manager and haptic protocol serializer (software decoupled).
  - `context/`: Environmental operating modes (Home, Road, Office), priority rules engine, decision matrix.
  - `controllers/`: Request handling and validation controllers.
  - `services/`: AlertService, AudioService, IntegrationService.
  - `tests/`: Complete automated pytest test suite (123 tests).
  - `utils/`: Logger, UUID generators, time helpers.
  - `outputs/`: Evaluation graphs, confusion matrices, classification reports.
- `config.py`: Central typed configuration with dataclasses and `.env` loading.
- `main.py`: FastAPI server bootstrap and entrypoint.
- `requirements.txt`: Python package dependencies.

---

## Running the Backend Server
```bash
# Run using Python uvicorn
python main.py --host 127.0.0.1 --port 8000
```
- Interactive Dashboard: `http://127.0.0.1:8000/`
- Swagger OpenAPI Docs: `http://127.0.0.1:8000/docs`

## Running Automated Tests
```bash
python -m pytest app/tests
```
