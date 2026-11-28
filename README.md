# SNKØNE Studio — 0.2.0 (Feed Vision)

Proyecto SwiftUI para iPhone, iOS 17+ como objetivo de despliegue; iOS 27 aún no probado. Es código fuente, no un IPA compilado. No publica automáticamente en Meta. No contiene credenciales ni requiere suscribirse a un gestor comercial.

## Compilar desde Windows con GitHub Actions
1. Crea un repositorio privado en GitHub y sube el contenido de esta carpeta, incluyendo `.github/workflows/ipa.yml`.
2. Usa la rama `main`; abre Actions > Build unsigned IPA > Run workflow.
3. Si termina correctamente, descarga el artifact `SNKONEStudio-unsigned`, extrae el IPA y fírmalo en ESign con un certificado y perfil válidos. No subas tu p12 ni contraseñas al repositorio.
4. Prueba la importación, edición, persistencia, calendario y desbloqueo antes de utilizar datos reales. Si falla el build, consulta el log de Xcode.

## Configurar IA (opcional)
El Vault y el calendario funcionan localmente sin servidor. Para generar captions, despliega `backend/` en un servidor Python privado con HTTPS, autenticación y control de presupuesto. Ejemplo local de desarrollo (no accesible desde la app hasta exponerlo mediante HTTPS):

```sh
cd backend
python -m venv .venv
# activar el entorno según tu sistema
pip install -r requirements.txt
export OPENAI_API_KEY='TU_CLAVE' # solo servidor, nunca GitHub ni IPA
export STUDIO_TOKEN='TOKEN_ALEATORIO_LARGO'
export OPENAI_MODEL='gpt-4.1-mini' # verificar acceso y precio de tu cuenta
uvicorn main:app --host 127.0.0.1 --port 8000
```

En producción, configura las variables de entorno mediante el proveedor de hosting; usa un proxy HTTPS, límites de solicitudes y tamaño, y alertas y límites de uso propios. No uses la clave OpenAI como token Studio. El presupuesto en la plataforma no debe tratarse como un límite duro garantizado. En la pestaña Marca de la app, configura la URL HTTPS base y el token Studio. La API se cobra aparte de ChatGPT Plus. La app enviará instrucciones, referencias, notas y hasta 4 fotogramas/fotos al servidor y a OpenAI cuando solicites generar. El servidor de ejemplo no guarda intencionalmente solicitudes, pero revisa las políticas de retención del proveedor y de OpenAI. No envíes información sensible. La transcripción de audio todavía no se incluye.

## Incluido en el código
- Vault local, búsqueda por título/notas/etiquetas, importación múltiple (hasta 100 archivos por selección), editor, generación individual y por lote (secuencial, para al primer error).
- Perfil de marca y referencias de captions; últimas 10 descripciones como contexto para reducir repeticiones (sin garantía de originalidad).
- API opcional para generar versiones Instagram/Facebook, hashtags, SEO, hook, CTA y comentario fijado.
- Planificador local, meta por defecto 5 fotos y 15 Reels al día. Distribución por franjas horarias; contabiliza piezas locales planificadas y publicadas con fecha, evita coincidencias exactas. No consulta los límites de Meta.
- Estados manuales, métricas introducidas manualmente, exportación JSON de metadatos, bloqueo mediante autenticación del dispositivo (Face ID o código), token del servidor en Keychain.
- Se conserva el archivo original; la reducción de tamaño de fotogramas se usa solo para IA.

## Feed Vision (nuevo)
- Desde Inicio o Calendario, abre Feed Vision. Edita usuario, nombre, biografía y avatar local.
- Importa las publicaciones existentes y marca cada una como publicada manualmente, con su fecha real, para recrear el perfil actual. Planifica contenido futuro en Calendario.
- Selecciona Actual, 7 días, 30 días o Todo; alterna Perfil, Reels y Fotos. Cuadrícula 3:4 aproximada y portadas de Reels 9:16 en su pestaña.
- Mantén pulsada una publicación para editar, fijar en la simulación, ocultar un Reel de la cuadrícula o elegir intercambio. Arrastra una pieza planificada sobre otra o usa el menú de intercambio; confirma para actualizar las dos fechas locales. No es un cambio real en Instagram. Los intercambios entre formatos pueden alterar los objetivos diarios por formato; revisa el calendario.
- Toca una pieza para previsualizar su imagen/portada, caption y hashtags. Desde el editor selecciona una portada personalizada de Reel. Se muestra imagen estática; no reproducción ni carrusel multiarchivo.
- Campos añadidos opcionales compatibles con JSON de v0.1.0. El avatar y portadas están en Media; el respaldo JSON sigue sin incluir multimedia.
- Las vistas no consultan Instagram y no muestran métricas inventadas. Fechas, publicaciones fijadas y recortes son aproximaciones locales.

## Pendiente / no implementado todavía
- Pruebas en Xcode y en iPhone; importación por streaming para archivos grandes, carruseles reales multiarchivo, reproducción de video, compartir archivos multimedia, borradores con historial, recuperación y respaldo integral con importación, detección de duplicados por hash, calendario mensual visual, grupos de hashtags y perfiles por red, análisis avanzado, audio/transcripción, publicación y métricas reales con Meta, bandeja de mensajes, sugerencias de tendencias, datos por plataforma y gestión de límites.
- El bloqueo local no equivale a cifrado integral de la biblioteca. No usar como única copia de datos importantes.
- La publicación autónoma requerirá servidor persistente, almacenamiento multimedia, OAuth, permisos, comprobación de límites, seguimiento de estados, idempotencia y reconciliación por plataforma; no confiar en tareas iOS en segundo plano.

## Validación realizada
Se ejecutó el analizador sintáctico de Swift en Linux y se verificó la sintaxis Python. No hay Xcode/iOS SDK en el entorno actual; no se afirma que el proyecto compile o funcione en dispositivo. No se desplegó ni probó la API contra OpenAI. El workflow está preparado para realizar la primera compilación real.
