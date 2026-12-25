plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.teddytales.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications считает время уведомлений через
        // java.time — на старых Android его даёт только desugaring.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Тот же идентификатор, что у iPhone-версии (BUNDLE_ID в codemagic.yaml).
        applicationId = "com.teddytales.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Подпись релиза (КП 17.2) — ключом из Codemagic. В сценарии с
    // `android_signing: teddytales_upload` Codemagic кладёт файл ключа на
    // машину сборки и отдаёт его через переменные CM_KEYSTORE_PATH,
    // CM_KEYSTORE_PASSWORD, CM_KEY_ALIAS, CM_KEY_PASSWORD. Сам ключ в
    // репозиторий не кладётся никогда (android/.gitignore: *.jks,
    // *.keystore). Как создать и загрузить — docs/release-android.md.
    //
    // Без ключа (12.12, выбрано как безопаснее):
    //  - AAB для Google Play не собирается вовсе — сборка падает с понятной
    //    причиной: AAB с отладочной подписью Google всё равно не примет, а
    //    падение на машине Codemagic видно сразу, а не через час в консоли;
    //  - APK для проверки подписывается отладочным ключом с предупреждением
    //    в журнале: ставится на телефон, но следующая сборка с другим
    //    ключом встанет только после удаления прежней;
    //  - ключ подключён, но неполный (нет пароля, псевдонима или файла) —
    //    сборка падает: молча подменять ключ отладочным нельзя.
    val keystorePath = System.getenv("CM_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
    val releaseKey =
        keystorePath?.let { path ->
            val storePassword = System.getenv("CM_KEYSTORE_PASSWORD")
            val alias = System.getenv("CM_KEY_ALIAS")
            val keyPassword = System.getenv("CM_KEY_PASSWORD")
            val missing =
                listOfNotNull(
                    "CM_KEYSTORE_PASSWORD".takeIf { storePassword.isNullOrEmpty() },
                    "CM_KEY_ALIAS".takeIf { alias.isNullOrEmpty() },
                    "CM_KEY_PASSWORD".takeIf { keyPassword.isNullOrEmpty() },
                    "файл $path".takeIf { !file(path).isFile },
                )
            if (missing.isNotEmpty()) {
                throw GradleException(
                    "TeddyTales: ключ подписи подключён не полностью, нет: " +
                        missing.joinToString() +
                        ". Проверьте ключ teddytales_upload в Codemagic " +
                        "(docs/release-android.md).",
                )
            }
            listOf(path, storePassword!!, alias!!, keyPassword!!)
        }
    // `flutter build apk` зовёт задачу assembleRelease, `flutter build
    // appbundle` — bundleRelease. Отладочный запуск сюда не относится.
    val releaseTasks =
        gradle.startParameter.taskNames.filter { it.contains("release", ignoreCase = true) }
    val buildsBundle = releaseTasks.any { it.contains("bundle", ignoreCase = true) }

    signingConfigs {
        if (releaseKey != null) {
            create("upload") {
                storeFile = file(releaseKey[0])
                storePassword = releaseKey[1]
                keyAlias = releaseKey[2]
                keyPassword = releaseKey[3]
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                when {
                    releaseKey != null -> {
                        if (releaseTasks.isNotEmpty()) {
                            logger.lifecycle("TeddyTales: релиз подписан ключом Codemagic")
                        }
                        signingConfigs.getByName("upload")
                    }
                    buildsBundle -> throw GradleException(
                        "TeddyTales: AAB для Google Play без ключа подписи не " +
                            "собирается. Подключите android_signing: " +
                            "teddytales_upload (docs/release-android.md).",
                    )
                    else -> {
                        if (releaseTasks.isNotEmpty()) logger.warn(
                            "⚠ TeddyTales: ключа подписи нет — APK подписан " +
                                "отладочным ключом. Встанет на телефон, но " +
                                "следующая сборка с другим ключом — только после " +
                                "удаления этой (docs/release-android.md).",
                        )
                        signingConfigs.getByName("debug")
                    }
                }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
