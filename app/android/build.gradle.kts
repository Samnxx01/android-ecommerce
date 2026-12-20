import java.util.Base64

buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath("com.newrelic.agent.android:agent-gradle-plugin:7.8.6")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// Flutter reads dart-defines when the app plugin is applied. Supply only the
// public backend origin when the launcher did not forward either URL key.
project(":app") {
    val existing = findProperty("dart-defines")?.toString().orEmpty()
        .split(',').filter { it.isNotBlank() }
    val keys = listOf("API_BASE_URL_FLUTTER", "API_BASE_URL")
    val hasBackend = existing.any { encoded ->
        val entry = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
        entry.substringBefore('=') in keys
    }
    if (!hasBackend) {
        val env = rootProject.layout.projectDirectory.file("../.env")
        val lines = providers.fileContents(env).asText.orNull.orEmpty().lineSequence()
            .map { it.removePrefix("\uFEFF").trim() }
            .filter { it.contains('=') && it.substringBefore('=').trim() in keys }
            .associate {
                it.substringBefore('=').trim() to it.substringAfter('=').trim()
                    .removeSurrounding("\"").removeSurrounding("'")
            }
        val url = keys.firstNotNullOfOrNull { lines[it] }
        if (url != null) {
            val define = "API_BASE_URL_FLUTTER=$url".toByteArray(Charsets.UTF_8)
            extra["dart-defines"] = (existing + Base64.getEncoder().encodeToString(define))
                .joinToString(",")
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
