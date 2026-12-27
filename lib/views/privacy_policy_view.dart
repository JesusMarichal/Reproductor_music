import 'package:flutter/material.dart';

/// La política también se puede consultar sin conexión desde la aplicación.
/// Mantener este texto alineado con privacy/index.html al cambiar los datos.
class PrivacyPolicyView extends StatelessWidget {
  const PrivacyPolicyView({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Política de privacidad')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
        children: [
          Text('Kiss Music · AbstracDev', style: textTheme.labelLarge),
          const SizedBox(height: 8),
          Text(
            'Actualizada el 27 de diciembre de 2026',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          const Text(
            'Kiss Music reproduce música guardada en tu dispositivo. El perfil, las listas y las preferencias se guardan localmente.',
          ),
          const _Section(
            title: 'Datos en el dispositivo',
            body:
                'La aplicación lee archivos de audio y sus metadatos (título, artista, álbum, duración y carátula) para mostrarlos y reproducirlos. La búsqueda en Biblioteca se realiza en el dispositivo. Tu nombre y foto de perfil son opcionales y se guardan en el espacio privado de la app. También se guardan localmente favoritos, listas, nombres editados, tema, color e historial de trabajos de descarga. No se crea una cuenta.',
          ),
          const _Section(
            title: 'Permisos',
            body:
                'El permiso de audio o almacenamiento permite leer tu biblioteca. La cámara o galería se usan cuando eliges una foto de perfil. Las notificaciones, el servicio de reproducción y el bloqueo de suspensión permiten escuchar música en segundo plano. Internet y el estado de la red se usan para las funciones conectadas.',
          ),
          const _Section(
            title: 'Servicios externos',
            body:
                'Cuando falta una carátula, la app puede enviar el título y artista de la canción a Apple iTunes para buscar metadatos e imágenes. Al abrir la letra de una canción, primero revisa archivos locales y, si no la encuentra, puede enviar título, artista y duración a LRCLIB para buscarla. Estos servicios pueden recibir tu dirección IP. Si solicitas una descarga, la app envía al servidor KissMusic la dirección e identificador del video de YouTube, título, canal, miniatura, duración y configuración de la descarga; el servidor también puede recibir tu dirección IP. La app consulta a Google Play si existe una actualización obligatoria. La búsqueda en Internet se realiza a través del servidor KissMusic, que consulta YouTube y puede recibir el texto de búsqueda y tu dirección IP. No se integran redes publicitarias ni servicios de analítica.',
          ),
          const _Section(
            title: 'Conservación y seguridad',
            body:
                'El perfil, las preferencias, el historial y las letras consultadas o pegadas permanecen localmente hasta que los cambies, elimines los datos de la app o la desinstales. Puedes quitar la foto desde Perfil. Los archivos descargados se guardan en Music/KISS y pueden permanecer tras desinstalar la app; puedes borrarlos con el gestor de archivos. Las conexiones con Apple, Google, LRCLIB y el servidor KissMusic usan HTTPS. La conservación de datos en estos servicios depende de quienes los administren.',
          ),
          const _Section(
            title: 'Tus opciones y contacto',
            body:
                'Puedes editar tu nombre, quitar la foto, gestionar favoritos y listas, revocar permisos y borrar los datos de Kiss Music desde los ajustes de Android. Para consultas de privacidad, utiliza el correo de contacto del desarrollador indicado en la ficha de Kiss Music en Google Play.',
          ),
          const _Section(
            title: 'Cambios',
            body:
                'Si cambian las funciones o el tratamiento de datos, actualizaremos esta política e indicaremos la nueva fecha.',
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(body, style: textTheme.bodyMedium),
        ],
      ),
    );
  }
}
