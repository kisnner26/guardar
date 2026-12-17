# guardar

app de iphone para bajar videos de tiktok, reels de instagram y videos de x pegando solo el link. el archivo se guarda directo en fotos, sin pasar por icloud drive ni por la app archivos.

<p>
  <img src="docs/intro.jpg" width="240" alt="intro">
  <img src="docs/principal.jpg" width="240" alt="pantalla principal">
  <img src="docs/ajustes.jpg" width="240" alt="ajustes">
</p>

## que hace

- pega el link (o varios, uno por linea) y se guarda en fotos; tambien lo detecta del portapapeles al abrir
- tiktok en hd y sin marca de agua, fotos de carruseles incluidas
- reels de instagram sin cuenta; para los que bloquean la descarga se puede iniciar sesion dentro de la app
- videos, gif y fotos de tweets de x
- videos, galerias e imagenes de reddit, uniendo video y audio en el telefono
- streamable, bluesky, enlaces directos a mp4, mov, gif o imagen, y cualquier pagina que exponga un mp4
- permite detener un lote después del enlace actual. continuar procesa solo los pendientes y fallidos que quedan en el campo
- favoritos con estrella, búsqueda por título, autor, plataforma o enlace y opción de compartir todos los enlaces visibles
- historial local con portada, repetir, copiar y borrar; estadisticas por plataforma
- barra de progreso real y tarjeta de resultado con acceso directo a fotos
- accion "guardar video" para la app atajos y siri
- album propio opcional, vibracion, descarga al pegar o al abrir, todo configurable
- swiftui puro, sin dependencias, ios 17 o superior

## editar lote

abre el editor para añadir enlaces del portapapeles o importar un txt utf-8 de hasta 256 kb. puedes arrastrar filas, quitar enlaces, invertir el orden, agrupar por plataforma o compartir la cola. omitir ya descargados compara las urls exactas con el historial local.

guarda una lista con nombre para reutilizarla o combinarla con otra. aplicar devuelve la cola al campo principal para revisarla antes de descargar. cancelar descarta la edición de la cola. las listas guardadas se conservan.

sin historial evita registrar las descargas de la pantalla principal mientras esté activo. los archivos se siguen guardando en fotos. las listas y las descargas desde atajos son independientes.

## explorar el historial

- detalle permite abrir la publicación, generar un qr del enlace, añadir una nota y asignar una colección. las notas y colecciones se incluyen en la búsqueda.
- filtra por formato, periodo o colección. ordena por fecha, autor o cantidad de archivos.
- el botón aleatorio abre una ficha entre los resultados visibles. el gráfico resume los últimos siete días y destaca los cinco autores con más publicaciones de la selección.
- puedes deshacer la última eliminación individual mientras sigas en el historial. borrar todo es definitivo.

## como funciona

| origen | metodo |
| --- | --- |
| tiktok | servicio publico tikwm.com |
| instagram | pagina embebida del reel; si el embed esta bloqueado, la sesion del propio usuario |
| x | api publica de fxtwitter |
| reddit | json del post con la sesion del propio usuario; video y audio se unen con avfoundation |
| streamable | api publica de streamable |
| bluesky | api publica del appview y blob original del servidor del autor |
| enlaces y otras paginas | archivo directo, o el mp4 que exponga la pagina (og:video, video, json-ld) |

las sesiones de instagram y reddit viven solo en el almacen de la app y se borran desde ajustes. nada se envia a servidores propios: no existen.

## compilar

```bash
brew install xcodegen
TEAM_ID=TU_TEAM_ID xcodegen generate
open Guardar.xcodeproj
```

con una cuenta gratuita de apple la firma caduca a los 7 dias y el limite es de 3 apps de desarrollo por dispositivo.

## limites

- los origenes son externos y pueden cambiar sin aviso; si algo deja de funcionar, lo mas probable es el parser de ese origen
- no se descargan streams hls o dash (por ejemplo la mayoria de vimeo) ni youtube
- las capturas son de una version anterior: no muestran el historial ni los ajustes nuevos
- no descarga cuentas privadas
- pensada para uso personal; respeta los derechos de quien creo el contenido
