import java.net.URI
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firma de publicación: si existe android/key.properties (ignorado por git, con
// storeFile, storePassword, keyAlias y keyPassword) se firma con ese almacén;
// si no, con la clave de depuración, suficiente para instalar el APK en un
// teléfono o emulador de la demostración.
val propiedadesFirma = Properties().apply {
    val archivo = rootProject.file("key.properties")
    if (archivo.exists()) archivo.inputStream().use { load(it) }
}

// Valor de API_URL con que se construye la aplicación. Flutter entrega los
// --dart-define como una lista separada por comas de pares NOMBRE=valor
// codificados en Base64.
fun apiUrlDeLaCompilacion(): String =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.filter { it.isNotBlank() }
        ?.map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
        ?.firstOrNull { it.startsWith("API_URL=") }
        ?.removePrefix("API_URL=")
        ?.trim()
        .orEmpty()

// Escribe la configuración de seguridad de red de la compilación de
// publicación: todo el tráfico exige https, salvo el host de API_URL cuando
// esa dirección usa http.
abstract class GenerarSeguridadRed : DefaultTask() {
    @get:Input
    abstract val apiUrl: Property<String>

    @get:OutputDirectory
    abstract val salida: DirectoryProperty

    @TaskAction
    fun generar() {
        val uri = runCatching { URI(apiUrl.get()) }.getOrNull()
        val host = uri?.host
        val permitirHttp = uri?.scheme.equals("http", ignoreCase = true) && !host.isNullOrBlank()
        val dominio = if (permitirHttp) {
            val escapado = host!!
                .replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;")
            "    <domain-config cleartextTrafficPermitted=\"true\">\n" +
                "        <domain includeSubdomains=\"false\">$escapado</domain>\n" +
                "    </domain-config>\n"
        } else {
            ""
        }
        val destino = salida.get().dir("xml").asFile
        destino.mkdirs()
        destino.resolve("network_security_config.xml").writeText(
            "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n" +
                "<network-security-config>\n" +
                "    <base-config cleartextTrafficPermitted=\"false\"/>\n" +
                dominio +
                "</network-security-config>\n",
        )
    }
}

android {
    namespace = "com.example.upsglam_movil"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.upsglam_movil"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (propiedadesFirma.containsKey("storeFile")) {
            create("publicacion") {
                storeFile = rootProject.file(propiedadesFirma.getProperty("storeFile"))
                storePassword = propiedadesFirma.getProperty("storePassword")
                keyAlias = propiedadesFirma.getProperty("keyAlias")
                keyPassword = propiedadesFirma.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("publicacion")
                ?: signingConfigs.getByName("debug")
        }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variante ->
        val generar = tasks.register<GenerarSeguridadRed>(
            "generarSeguridadRed${variante.name.replaceFirstChar { it.uppercase() }}",
        ) {
            apiUrl.set(apiUrlDeLaCompilacion())
        }
        variante.sources.res?.addGeneratedSourceDirectory(generar, GenerarSeguridadRed::salida)
    }
}

flutter {
    source = "../.."
}
