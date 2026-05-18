# 🗺️ Guía de Scripts de Automatización - FastDDS Dynamic

Este documento detalla la función, orden de uso y flujo de trabajo de cada script (`.sh`) generado para el entorno local de desarrollo con **FastDDS** y serialización automática a **JSON / GeoJSON**.

---

## 🛠️ 1. Compilación del Entorno y Herramientas (Ciclo Completo)

### 🟢 `compilar_todo_desde_cero.sh`
* **Qué hace:** Es el script "limpiador y constructor" maestro. Instala las dependencias del sistema mediante `pacman`, clona los fuentes originales de `Fast-DDS-Gen` (v3.3.0), invoca a Gradle de forma nativa para construir el compilador Java (`fastddsgen.jar`), genera un IDL estándar de prueba (`Person.idl`), lo procesa e inyecta soporte JSON (`nlohmann/json`) en las cabeceras C++.
* **Cuándo usarlo:** Únicamente la primera vez que configuras el proyecto o si deseas destruir todo el entorno residual para reconstruir la herramienta `.jar` desde el código fuente original de GitHub.

### 🟢 `generar_todo_local.sh` / `todo_en_uno_idl.sh`
* **Qué hace:** Variaciones del flujo automatizado completo enfocadas en estructurar el workspace limpio. Enlazan la construcción del `.jar` con la generación automática de los nodos de transmisión típicos de DDS (Publicador/Suscriptor).

---

## ⚙️ 2. Flujo de Trabajo Diario (Modificación de Estructuras)

### 🔵 `autogenerar_codigo.sh`
* **Qué hace:** Es el script que más vas a usar en el día a día para tipos de datos estándar. No recompila Java (ahorrando mucho tiempo). Toma el archivo `idl/Person.idl`, llama a tu `fastddsgen.jar` local ya compilado para generar las clases `.cxx` y `.h` oficiales de FastDDS, y acto seguido **parchea automáticamente el `.h`** inyectando las funciones intrusivas `to_json` y `from_json`.
* **Cuándo usarlo:** Cada vez que modifiques los campos, variables o tipos dentro de tu `Person.idl` para actualizar el código C++.

### 🟣 `todo_en_uno_geojson.sh`
* **Qué hace:** Modifica por completo el enfoque del espacio de trabajo para trabajar con datos geográficos y cartográficos. Genera un IDL especializado libre de conflictos de nombres (`GeoFeature.idl`), invoca al `.jar` local y aplica un parcheado avanzado de traducción a formato **GeoJSON estricto** (manejando arrays dinámicos de coordenadas `[longitud, latitud]` y empaquetando atributos dinámicos). Reescribe `CMakeLists.txt` y los nodos para telemetría espacial.
* **Cuándo usarlo:** Cuando quieras cambiar tu arquitectura de pruebas de una estructura de datos convencional (`Person`) a un flujo de datos geoespaciales (`GeoJSON`).

---

## 🚀 3. Compilación de Aplicación C++ y Ejecución

### 🔴 `compilar_app.sh`
* **Qué hace:** Se encarga exclusivamente de la capa nativa de C++. Limpia los directorios binarios de CMake antiguos, configura el proyecto enlazando las librerías del sistema (`fastrtps`, `fastcdr`, `nlohmann_json`), compila los fuentes autogenerados y genera los dos ejecutables listos para producción.
* **Cuándo usarlo:** Después de ejecutar cualquiera de los scripts anteriores o siempre que realices cambios manuales en la lógica interna de `src/publisher.cpp` o `src/subscriber.cpp`.

---

## 🔄 Resumen de Flujo de Trabajo Recomendado

1. **Instalación Inicial:**
   ```bash
   ./compilar_todo_desde_cero.sh