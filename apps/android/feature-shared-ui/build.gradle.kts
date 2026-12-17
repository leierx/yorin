plugins {
    alias(mihonx.plugins.android.library)
    alias(mihonx.plugins.compose)
    alias(mihonx.plugins.spotless)
}

android {
    namespace = "yorin.feature.sharedui"
}

dependencies {
    api(projects.coreCapabilities)
    api(projects.navigation)
    api(projects.designSystem)
    api(projects.featureVm)
    api(projects.i18n)
    implementation(projects.icons.materialSymbols)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.material3)
}
