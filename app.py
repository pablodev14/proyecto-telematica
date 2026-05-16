"""
Servicio Telemático - Aplicación Web Flask
Autor: Estudiante
Descripción: API REST con interfaz web para gestión de tareas telemáticas
"""

from flask import Flask, jsonify, request, render_template_string
from datetime import datetime
import os
import socket

app = Flask(__name__)

# ─── Datos en memoria (sin base de datos para simplicidad) ───────────────────
tasks = [
    {"id": 1, "title": "Configurar servidor Nginx", "status": "completado", "created_at": "2024-01-01"},
    {"id": 2, "title": "Desplegar contenedores Docker", "status": "en_progreso", "created_at": "2024-01-02"},
    {"id": 3, "title": "Configurar Terraform en AWS", "status": "pendiente", "created_at": "2024-01-03"},
]
next_id = 4

# ─── Template HTML principal ─────────────────────────────────────────────────
HTML_TEMPLATE = """
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Servicio Telemático</title>
    <style>
        * { box-sizing: border-box; margin: 0; padding: 0; }
        body { font-family: 'Segoe UI', sans-serif; background: #0f172a; color: #e2e8f0; min-height: 100vh; }
        header { background: linear-gradient(135deg, #1e40af, #7c3aed); padding: 2rem; text-align: center; }
        header h1 { font-size: 2rem; font-weight: 700; }
        header p { color: #bfdbfe; margin-top: 0.5rem; }
        .container { max-width: 900px; margin: 2rem auto; padding: 0 1rem; }
        .info-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 1rem; margin-bottom: 2rem; }
        .info-card { background: #1e293b; border-radius: 12px; padding: 1.2rem; border: 1px solid #334155; }
        .info-card .label { color: #64748b; font-size: 0.8rem; text-transform: uppercase; letter-spacing: 1px; }
        .info-card .value { font-size: 1.2rem; font-weight: 600; color: #38bdf8; margin-top: 0.3rem; }
        .section { background: #1e293b; border-radius: 12px; padding: 1.5rem; margin-bottom: 1.5rem; border: 1px solid #334155; }
        .section h2 { font-size: 1.1rem; color: #94a3b8; margin-bottom: 1rem; }
        .add-form { display: flex; gap: 0.75rem; margin-bottom: 1rem; }
        .add-form input { flex: 1; background: #0f172a; border: 1px solid #334155; color: #e2e8f0; padding: 0.6rem 1rem; border-radius: 8px; font-size: 0.95rem; }
        .btn { padding: 0.6rem 1.2rem; border: none; border-radius: 8px; cursor: pointer; font-weight: 600; font-size: 0.9rem; transition: opacity 0.2s; }
        .btn:hover { opacity: 0.85; }
        .btn-primary { background: #3b82f6; color: white; }
        .btn-danger { background: #ef4444; color: white; padding: 0.3rem 0.7rem; font-size: 0.8rem; }
        .task-list { list-style: none; }
        .task-item { display: flex; align-items: center; justify-content: space-between; padding: 0.75rem; background: #0f172a; border-radius: 8px; margin-bottom: 0.5rem; border: 1px solid #1e293b; }
        .task-title { font-size: 0.95rem; }
        .badge { padding: 0.2rem 0.6rem; border-radius: 20px; font-size: 0.75rem; font-weight: 600; }
        .badge-completado { background: #14532d; color: #4ade80; }
        .badge-en_progreso { background: #713f12; color: #fbbf24; }
        .badge-pendiente { background: #1e3a5f; color: #60a5fa; }
        .endpoints { font-family: monospace; font-size: 0.85rem; }
        .endpoint { display: flex; gap: 1rem; padding: 0.5rem; border-bottom: 1px solid #1e293b; }
        .method { padding: 0.15rem 0.5rem; border-radius: 4px; font-weight: 700; min-width: 60px; text-align: center; }
        .get { background: #1e40af; color: #93c5fd; }
        .post { background: #14532d; color: #86efac; }
        .delete { background: #7f1d1d; color: #fca5a5; }
        .put { background: #713f12; color: #fde68a; }
    </style>
</head>
<body>
    <header>
        <h1>🌐 Servicio Telemático</h1>
        <p>Despliegue automatizado con Docker + AWS + Terraform</p>
    </header>
    <div class="container">
        <div class="info-grid">
            <div class="info-card"><div class="label">Hostname</div><div class="value">{{ hostname }}</div></div>
            <div class="info-card"><div class="label">Versión</div><div class="value">v1.0.0</div></div>
            <div class="info-card"><div class="label">Estado</div><div class="value" style="color:#4ade80">● Online</div></div>
        </div>

        <div class="section">
            <h2>📋 Gestión de Tareas</h2>
            <div class="add-form">
                <input type="text" id="taskInput" placeholder="Nueva tarea..." />
                <button class="btn btn-primary" onclick="addTask()">Agregar</button>
            </div>
            <ul class="task-list" id="taskList">
                {% for task in tasks %}
                <li class="task-item" id="task-{{ task.id }}">
                    <span class="task-title">{{ task.title }}</span>
                    <div style="display:flex;gap:0.5rem;align-items:center">
                        <span class="badge badge-{{ task.status }}">{{ task.status }}</span>
                        <button class="btn btn-danger" onclick="deleteTask({{ task.id }})">✕</button>
                    </div>
                </li>
                {% endfor %}
            </ul>
        </div>

        <div class="section">
            <h2>🔌 API Endpoints</h2>
            <div class="endpoints">
                <div class="endpoint"><span class="method get">GET</span><span>/api/tasks - Listar todas las tareas</span></div>
                <div class="endpoint"><span class="method post">POST</span><span>/api/tasks - Crear nueva tarea</span></div>
                <div class="endpoint"><span class="method put">PUT</span><span>/api/tasks/&lt;id&gt; - Actualizar tarea</span></div>
                <div class="endpoint"><span class="method delete">DELETE</span><span>/api/tasks/&lt;id&gt; - Eliminar tarea</span></div>
                <div class="endpoint"><span class="method get">GET</span><span>/health - Estado del servicio</span></div>
                <div class="endpoint"><span class="method get">GET</span><span>/api/info - Información del sistema</span></div>
            </div>
        </div>
    </div>

    <script>
        async function addTask() {
            const input = document.getElementById('taskInput');
            if (!input.value.trim()) return;
            const res = await fetch('/api/tasks', {
                method: 'POST',
                headers: {'Content-Type': 'application/json'},
                body: JSON.stringify({title: input.value.trim()})
            });
            const task = await res.json();
            const li = document.createElement('li');
            li.className = 'task-item';
            li.id = 'task-' + task.id;
            li.innerHTML = `<span class="task-title">${task.title}</span>
                <div style="display:flex;gap:0.5rem;align-items:center">
                    <span class="badge badge-pendiente">pendiente</span>
                    <button class="btn btn-danger" onclick="deleteTask(${task.id})">✕</button>
                </div>`;
            document.getElementById('taskList').appendChild(li);
            input.value = '';
        }

        async function deleteTask(id) {
            await fetch('/api/tasks/' + id, {method: 'DELETE'});
            document.getElementById('task-' + id)?.remove();
        }
    </script>
</body>
</html>
"""

# ─── Rutas ────────────────────────────────────────────────────────────────────

@app.route('/')
def index():
    """Página principal con interfaz web."""
    return render_template_string(HTML_TEMPLATE, tasks=tasks, hostname=socket.gethostname())


@app.route('/health')
def health():
    """Health check para el load balancer y contenedor."""
    return jsonify({
        "status": "healthy",
        "timestamp": datetime.utcnow().isoformat(),
        "hostname": socket.gethostname(),
        "version": "1.0.0"
    }), 200


@app.route('/api/info')
def info():
    """Información del sistema y entorno."""
    return jsonify({
        "service": "Servicio Telemático",
        "version": "1.0.0",
        "hostname": socket.gethostname(),
        "environment": os.getenv("ENVIRONMENT", "production"),
        "timestamp": datetime.utcnow().isoformat(),
        "tasks_count": len(tasks)
    })


@app.route('/api/tasks', methods=['GET'])
def get_tasks():
    """Retorna todas las tareas."""
    return jsonify(tasks)


@app.route('/api/tasks', methods=['POST'])
def create_task():
    """Crea una nueva tarea."""
    global next_id
    data = request.get_json()
    if not data or not data.get('title'):
        return jsonify({"error": "El campo 'title' es requerido"}), 400
    task = {
        "id": next_id,
        "title": data['title'],
        "status": data.get('status', 'pendiente'),
        "created_at": datetime.utcnow().strftime('%Y-%m-%d')
    }
    tasks.append(task)
    next_id += 1
    return jsonify(task), 201


@app.route('/api/tasks/<int:task_id>', methods=['PUT'])
def update_task(task_id):
    """Actualiza una tarea existente."""
    task = next((t for t in tasks if t['id'] == task_id), None)
    if not task:
        return jsonify({"error": "Tarea no encontrada"}), 404
    data = request.get_json()
    if 'title' in data:
        task['title'] = data['title']
    if 'status' in data:
        task['status'] = data['status']
    return jsonify(task)


@app.route('/api/tasks/<int:task_id>', methods=['DELETE'])
def delete_task(task_id):
    """Elimina una tarea."""
    global tasks
    original_len = len(tasks)
    tasks = [t for t in tasks if t['id'] != task_id]
    if len(tasks) == original_len:
        return jsonify({"error": "Tarea no encontrada"}), 404
    return jsonify({"message": f"Tarea {task_id} eliminada"}), 200


if __name__ == '__main__':
    port = int(os.getenv('PORT', 5000))
    debug = os.getenv('DEBUG', 'false').lower() == 'true'
    app.run(host='0.0.0.0', port=port, debug=debug)
