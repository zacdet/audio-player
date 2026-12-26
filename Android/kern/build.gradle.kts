import org.gradle.api.tasks.testing.logging.TestExceptionFormat
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
}

dependencies {
    api(libs.coroutines.core)
    implementation(libs.serialization.json)
    testImplementation(libs.kotlin.test)
}

tasks.test {
    useJUnitPlatform()
    // Dieselben Testdateien wie im Swift-Kern.
    val fixtures = rootDir.resolve("../Kern/Tests/KernTests/Fixtures")
    inputs.dir(fixtures)
    systemProperty("fixtures", fixtures.absolutePath)
    // Umlaute in Dateinamen.
    environment("LC_ALL", "C.UTF-8")
    systemProperty("sun.jnu.encoding", "UTF-8")
    testLogging {
        events("failed")
        exceptionFormat = TestExceptionFormat.FULL
    }
    addTestListener(object : TestListener {
        override fun beforeSuite(suite: TestDescriptor) = Unit
        override fun beforeTest(testDescriptor: TestDescriptor) = Unit
        override fun afterTest(testDescriptor: TestDescriptor, result: TestResult) = Unit
        override fun afterSuite(suite: TestDescriptor, result: TestResult) {
            if (suite.parent == null) {
                println("Tests: ${result.testCount}, fehlgeschlagen: ${result.failedTestCount}, übersprungen: ${result.skippedTestCount}")
            }
        }
    })
}
