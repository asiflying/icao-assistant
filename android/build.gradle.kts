allprojects {
    repositories {
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/central") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        google()
        mavenCentral()
    }
}

// 插件子工程（如 :shared_preferences_android）的 buildscript classpath 仓库
// 默认硬编码 google()/mavenCentral()，国内直连不稳定；
// 在根工程注入阿里云镜像并置于最前，Gradle 按声明顺序解析，优先命中镜像。
subprojects {
    buildscript {
        repositories {
            maven { url = uri("https://maven.aliyun.com/repository/google") }
            maven { url = uri("https://maven.aliyun.com/repository/central") }
            maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
            google()
            mavenCentral()
        }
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
subprojects {
    project.evaluationDependsOn(":app")
}

// :file_picker 的 compileSdk 兜底
//
// 为什么需要：file_picker 8.3.7 的 android/build.gradle 把 compileSdk 写死为 34，
// 而它依赖的 flutter_plugin_android_lifecycle（解析到 2.0.35）要求「依赖方至少
// 编译到 API 36」，AGP 的 checkReleaseAarMetadata 因此直接判定构建失败
// （:file_picker:checkReleaseAarMetadata）。这只影响**编译期 API 级别**，
// 不改 targetSdk / minSdk，也不改插件源码与 pubspec 版本约束。
// 不改 pubspec：宁可在这里覆盖编译版本，也不去降级 flutter_plugin_android_lifecycle
// （降级会牵动 url_launcher / share_plus 等其它插件的解析结果，风险更大）。
// 用 Groovy 动态赋值（instead of 直接引用 AGP 类型）避免根脚本为引入 AGP
// classpath 而增加耦合，新/旧 DSL 两条路径都试一次，失败只告警不中断构建。
subprojects {
    if (name == "file_picker") {
        afterEvaluate {
            val androidExtension = extensions.findByName("android")
            if (androidExtension != null) {
                try {
                    // 新 DSL：var compileSdk: Int?
                    androidExtension.withGroovyBuilder { setProperty("compileSdk", 36) }
                } catch (error: Throwable) {
                    try {
                        // 旧 DSL：compileSdkVersion(int)
                        val method = androidExtension.javaClass.methods.firstOrNull {
                            it.name == "compileSdkVersion" &&
                                it.parameterTypes.size == 1 &&
                                it.parameterTypes[0] == Int::class.javaPrimitiveType
                        }
                        if (method != null) {
                            method.invoke(androidExtension, 36)
                        } else {
                            logger.warn("[file_picker] 未找到可用的 compileSdk 设置入口：$error")
                        }
                    } catch (inner: Throwable) {
                        logger.warn("[file_picker] 设置 compileSdk=36 失败：$inner")
                    }
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
