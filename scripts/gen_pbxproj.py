#!/usr/bin/env python3
"""Generate SINotify.xcodeproj/project.pbxproj for the SINotify iPhone/iPad app."""
import hashlib
import os
import sys

ROOT = sys.argv[1]  # the SINotify project folder
SOURCES = ["SINotifyApp.swift", "Keychain.swift", "APIClient.swift", "Alerts.swift", "ContentView.swift", "AppModel.swift", "HomeView.swift", "SettingsView.swift", "ConnectionBubble.swift", "Accessibility.swift", "Links.swift", "Finder.swift", "Screens.swift", "MessagesView.swift", "CheckHistory.swift", "MessageFilter.swift", "ShelfView.swift", "NotificationSettingsView.swift", "Feedback.swift", "Language.swift"]
BUNDLE_ID = "local.sinotify"
# Translations: the app's words, and the permission text iOS shows. English and Simplified Chinese.
CATALOGS = ["Localizable.xcstrings", "InfoPlist.xcstrings"]
# (target name, folder under Tests, source files, product type)
TESTS = [
    ("SINotifyTests", "Unit", ["LogicTests.swift", "AppModelTests.swift", "FinderTests.swift", "OrganiseTests.swift", "LanguageTests.swift"], "com.apple.product-type.bundle.unit-test"),
    ("SINotifyUITests", "UI", ["SINotifyScreenTests.swift"], "com.apple.product-type.bundle.ui-testing"),
]


def oid(name: str) -> str:
    # Stable 24-hex-char object IDs derived from a name.
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()


PROJ = oid("project")
MAIN_GROUP = oid("maingroup")
SRC_GROUP = oid("group.Sources")
APP_GROUP = oid("group.SINotify")
PRODUCTS_GROUP = oid("group.Products")
PRODUCT = oid("product.app")
TARGET = oid("target")
PROJ_CFG_LIST = oid("cfglist.project")
TGT_CFG_LIST = oid("cfglist.target")
PROJ_DEBUG = oid("cfg.project.debug")
PROJ_RELEASE = oid("cfg.project.release")
TGT_DEBUG = oid("cfg.target.debug")
TGT_RELEASE = oid("cfg.target.release")
SRC_PHASE = oid("phase.sources")
FW_PHASE = oid("phase.frameworks")
RES_PHASE = oid("phase.resources")

ASSETS_REF = oid("fileref.Assets")
ASSETS_BUILD = oid("buildfile.Assets")

file_refs = {f: oid("fileref." + f) for f in SOURCES}
build_files = {f: oid("buildfile." + f) for f in SOURCES}

TESTS_GROUP = oid("group.Tests")

lines = []
w = lines.append


def tid(kind, name):
    return oid(f"test.{kind}.{name}")

w("// !$*UTF8*$!")
w("{")
w("\tarchiveVersion = 1;")
w("\tclasses = {")
w("\t};")
w("\tobjectVersion = 70;")
w("\tobjects = {")

w("")
w("/* Begin PBXBuildFile section */")
for f in SOURCES:
    w(f"\t\t{build_files[f]} /* {f} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_refs[f]} /* {f} */; }};")
w(f"\t\t{ASSETS_BUILD} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ASSETS_REF} /* Assets.xcassets */; }};")
for f in CATALOGS:
    w(f"\t\t{oid('buildfile.' + f)} /* {f} in Resources */ = {{isa = PBXBuildFile; fileRef = {oid('fileref.' + f)} /* {f} */; }};")
for name, _, files, _ in TESTS:
    for f in files:
        w(f"\t\t{tid('build', f)} /* {f} in Sources */ = {{isa = PBXBuildFile; fileRef = {tid('ref', f)} /* {f} */; }};")
w("/* End PBXBuildFile section */")

w("")
w("/* Begin PBXContainerItemProxy section */")
for name, _, _, _ in TESTS:
    w(f"\t\t{tid('proxy', name)} /* PBXContainerItemProxy */ = {{isa = PBXContainerItemProxy; containerPortal = {PROJ} /* Project object */; proxyType = 1; remoteGlobalIDString = {TARGET}; remoteInfo = SINotify; }};")
w("/* End PBXContainerItemProxy section */")

w("")
w("/* Begin PBXFileReference section */")
for f in SOURCES:
    w(f"\t\t{file_refs[f]} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {f}; sourceTree = \"<group>\"; }};")
for f in CATALOGS:
    w(f"\t\t{oid('fileref.' + f)} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = text.json.xcstrings; path = {f}; sourceTree = \"<group>\"; }};")
w(f"\t\t{PRODUCT} /* SINotify.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = SINotify.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
w(f"\t\t{ASSETS_REF} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};")
for name, _, files, _ in TESTS:
    for f in files:
        w(f"\t\t{tid('ref', f)} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {f}; sourceTree = \"<group>\"; }};")
    w(f"\t\t{tid('product', name)} /* {name}.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {name}.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")
w("/* End PBXFileReference section */")

w("")
w("/* Begin PBXFrameworksBuildPhase section */")
w(f"\t\t{FW_PHASE} /* Frameworks */ = {{")
w("\t\t\tisa = PBXFrameworksBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
for name, _, _, _ in TESTS:
    w(f"\t\t{tid('frameworks', name)} /* Frameworks */ = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};")
w("/* End PBXFrameworksBuildPhase section */")

w("")
w("/* Begin PBXGroup section */")
w(f"\t\t{MAIN_GROUP} = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
w(f"\t\t\t\t{SRC_GROUP} /* Sources */,")
w(f"\t\t\t\t{TESTS_GROUP} /* Tests */,")
w(f"\t\t\t\t{PRODUCTS_GROUP} /* Products */,")
w("\t\t\t);")
w("\t\t\tsourceTree = \"<group>\";")
w("\t\t};")
w(f"\t\t{SRC_GROUP} /* Sources */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
w(f"\t\t\t\t{APP_GROUP} /* SINotify */,")
w("\t\t\t);")
w("\t\t\tpath = Sources;")
w("\t\t\tsourceTree = \"<group>\";")
w("\t\t};")
w(f"\t\t{APP_GROUP} /* SINotify */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
for f in SOURCES:
    w(f"\t\t\t\t{file_refs[f]} /* {f} */,")
w(f"\t\t\t\t{ASSETS_REF} /* Assets.xcassets */,")
for f in CATALOGS:
    w(f"\t\t\t\t{oid('fileref.' + f)} /* {f} */,")
w("\t\t\t);")
w("\t\t\tpath = SINotify;")
w("\t\t\tsourceTree = \"<group>\";")
w("\t\t};")
w(f"\t\t{TESTS_GROUP} /* Tests */ = {{isa = PBXGroup; children = ({', '.join(tid('group', n) for n, _, _, _ in TESTS)}, ); path = Tests; sourceTree = \"<group>\"; }};")
for name, folder, files, _ in TESTS:
    w(f"\t\t{tid('group', name)} /* {folder} */ = {{isa = PBXGroup; children = ({', '.join(tid('ref', f) for f in files)}, ); path = {folder}; sourceTree = \"<group>\"; }};")
w(f"\t\t{PRODUCTS_GROUP} /* Products */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
w(f"\t\t\t\t{PRODUCT} /* SINotify.app */,")
for name, _, _, _ in TESTS:
    w(f"\t\t\t\t{tid('product', name)} /* {name}.xctest */,")
w("\t\t\t);")
w("\t\t\tname = Products;")
w("\t\t\tsourceTree = \"<group>\";")
w("\t\t};")
w("/* End PBXGroup section */")

w("")
w("/* Begin PBXNativeTarget section */")
w(f"\t\t{TARGET} /* SINotify */ = {{")
w("\t\t\tisa = PBXNativeTarget;")
w(f"\t\t\tbuildConfigurationList = {TGT_CFG_LIST} /* Build configuration list for PBXNativeTarget \"SINotify\" */;")
w("\t\t\tbuildPhases = (")
w(f"\t\t\t\t{SRC_PHASE} /* Sources */,")
w(f"\t\t\t\t{FW_PHASE} /* Frameworks */,")
w(f"\t\t\t\t{RES_PHASE} /* Resources */,")
w("\t\t\t);")
w("\t\t\tbuildRules = (")
w("\t\t\t);")
w("\t\t\tdependencies = (")
w("\t\t\t);")
w("\t\t\tname = SINotify;")
w("\t\t\tproductName = SINotify;")
w(f"\t\t\tproductReference = {PRODUCT} /* SINotify.app */;")
w("\t\t\tproductType = \"com.apple.product-type.application\";")
w("\t\t};")
for name, _, _, kind in TESTS:
    w(f"\t\t{tid('target', name)} /* {name} */ = {{isa = PBXNativeTarget; buildConfigurationList = {tid('cfglist', name)}; buildPhases = ({tid('sources', name)}, {tid('frameworks', name)}, ); buildRules = (); dependencies = ({tid('dependency', name)}, ); name = {name}; productName = {name}; productReference = {tid('product', name)}; productType = \"{kind}\"; }};")
w("/* End PBXNativeTarget section */")

w("")
w("/* Begin PBXTargetDependency section */")
for name, _, _, _ in TESTS:
    w(f"\t\t{tid('dependency', name)} /* PBXTargetDependency */ = {{isa = PBXTargetDependency; target = {TARGET}; targetProxy = {tid('proxy', name)}; }};")
w("/* End PBXTargetDependency section */")

w("")
w("/* Begin PBXProject section */")
w(f"\t\t{PROJ} /* Project object */ = {{")
w("\t\t\tisa = PBXProject;")
w("\t\t\tattributes = {")
w("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
w("\t\t\t\tLastUpgradeCheck = 2600;")
w("\t\t\t\tTargetAttributes = {")
w(f"\t\t\t\t\t{TARGET} = {{")
w("\t\t\t\t\t\tCreatedOnToolsVersion = 26.0;")
w("\t\t\t\t\t};")
for name, _, _, _ in TESTS:
    w(f"\t\t\t\t\t{tid('target', name)} = {{CreatedOnToolsVersion = 26.0; TestTargetID = {TARGET}; }};")
w("\t\t\t\t};")
w("\t\t\t};")
w(f"\t\t\tbuildConfigurationList = {PROJ_CFG_LIST} /* Build configuration list for PBXProject \"SINotify\" */;")
w("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
w("\t\t\tdevelopmentRegion = en;")
w("\t\t\thasScannedForEncodings = 0;")
w("\t\t\tknownRegions = (")
w("\t\t\t\ten,")
w("\t\t\t\tBase,")
w("\t\t\t\t\"zh-Hans\",")
w("\t\t\t);")
w(f"\t\t\tmainGroup = {MAIN_GROUP};")
w(f"\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;")
w("\t\t\tprojectDirPath = \"\";")
w("\t\t\tprojectRoot = \"\";")
w("\t\t\ttargets = (")
w(f"\t\t\t\t{TARGET} /* SINotify */,")
for name, _, _, _ in TESTS:
    w(f"\t\t\t\t{tid('target', name)} /* {name} */,")
w("\t\t\t);")
w("\t\t};")
w("/* End PBXProject section */")

w("")
w("/* Begin PBXResourcesBuildPhase section */")
w(f"\t\t{RES_PHASE} /* Resources */ = {{")
w("\t\t\tisa = PBXResourcesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
w(f"\t\t\t\t{ASSETS_BUILD} /* Assets.xcassets in Resources */,")
for f in CATALOGS:
    w(f"\t\t\t\t{oid('buildfile.' + f)} /* {f} in Resources */,")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
w("/* End PBXResourcesBuildPhase section */")

w("")
w("/* Begin PBXSourcesBuildPhase section */")
w(f"\t\t{SRC_PHASE} /* Sources */ = {{")
w("\t\t\tisa = PBXSourcesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
for f in SOURCES:
    w(f"\t\t\t\t{build_files[f]} /* {f} in Sources */,")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
for name, _, files, _ in TESTS:
    w(f"\t\t{tid('sources', name)} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({', '.join(tid('build', f) for f in files)}, ); runOnlyForDeploymentPostprocessing = 0; }};")
w("/* End PBXSourcesBuildPhase section */")

common_project = [
    "ALWAYS_SEARCH_USER_PATHS = NO;",
    "CLANG_ENABLE_MODULES = YES;",
    "IPHONEOS_DEPLOYMENT_TARGET = 17.0;",
    "SDKROOT = iphoneos;",
    "SWIFT_VERSION = 5.0;",
    "SWIFT_STRICT_CONCURRENCY = minimal;",
    "SWIFT_EMIT_LOC_STRINGS = YES;",
    "LOCALIZATION_PREFERS_STRING_CATALOGS = YES;",
    "TARGETED_DEVICE_FAMILY = \"1,2\";",
]
target_common = [
    f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};",
    "PRODUCT_NAME = \"$(TARGET_NAME)\";",
    "GENERATE_INFOPLIST_FILE = YES;",
    "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
    "INFOPLIST_KEY_CFBundleDisplayName = \"SI Notify\";",
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;",
    "INFOPLIST_FILE = Info.plist;",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = UIInterfaceOrientationPortrait;",
    "MARKETING_VERSION = 0.1;",
    "CURRENT_PROJECT_VERSION = 1;",
    "CODE_SIGN_STYLE = Automatic;",
    "SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
    "SWIFT_VERSION = 5.0;",
    "ENABLE_PREVIEWS = YES;",
    "LD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\");",
]


def config(cfg_id, name, settings):
    w(f"\t\t{cfg_id} /* {name} */ = {{")
    w("\t\t\tisa = XCBuildConfiguration;")
    w("\t\t\tbuildSettings = {")
    for s in settings:
        w(f"\t\t\t\t{s}")
    w("\t\t\t};")
    w(f"\t\t\tname = {name};")
    w("\t\t};")


w("")
w("/* Begin XCBuildConfiguration section */")
config(PROJ_DEBUG, "Debug", common_project + ["SWIFT_OPTIMIZATION_LEVEL = \"-Onone\";", "DEBUG_INFORMATION_FORMAT = dwarf;", "ONLY_ACTIVE_ARCH = YES;", "ENABLE_TESTABILITY = YES;"])
config(PROJ_RELEASE, "Release", common_project + ["SWIFT_COMPILATION_MODE = wholemodule;", "DEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";"])
config(TGT_DEBUG, "Debug", target_common)
config(TGT_RELEASE, "Release", target_common)
for name, folder, _, _ in TESTS:
    settings = [
        f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}.{folder.lower()}tests;",
        "PRODUCT_NAME = \"$(TARGET_NAME)\";",
        "GENERATE_INFOPLIST_FILE = YES;",
        "CODE_SIGN_STYLE = Automatic;",
        "SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "SWIFT_VERSION = 5.0;",
        "LD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\", \"@loader_path/Frameworks\");",
    ]
    if folder == "Unit":
        settings += ["TEST_HOST = \"$(BUILT_PRODUCTS_DIR)/SINotify.app/SINotify\";", "BUNDLE_LOADER = \"$(TEST_HOST)\";"]
    else:
        settings += ["TEST_TARGET_NAME = SINotify;"]
    config(tid("debug", name), "Debug", settings)
    config(tid("release", name), "Release", settings)
w("/* End XCBuildConfiguration section */")

w("")
w("/* Begin XCConfigurationList section */")
w(f"\t\t{PROJ_CFG_LIST} /* Build configuration list for PBXProject \"SINotify\" */ = {{")
w("\t\t\tisa = XCConfigurationList;")
w("\t\t\tbuildConfigurations = (")
w(f"\t\t\t\t{PROJ_DEBUG} /* Debug */,")
w(f"\t\t\t\t{PROJ_RELEASE} /* Release */,")
w("\t\t\t);")
w("\t\t\tdefaultConfigurationIsVisible = 0;")
w("\t\t\tdefaultConfigurationName = Release;")
w("\t\t};")
w(f"\t\t{TGT_CFG_LIST} /* Build configuration list for PBXNativeTarget \"SINotify\" */ = {{")
w("\t\t\tisa = XCConfigurationList;")
w("\t\t\tbuildConfigurations = (")
w(f"\t\t\t\t{TGT_DEBUG} /* Debug */,")
w(f"\t\t\t\t{TGT_RELEASE} /* Release */,")
w("\t\t\t);")
w("\t\t\tdefaultConfigurationIsVisible = 0;")
w("\t\t\tdefaultConfigurationName = Release;")
w("\t\t};")
for name, _, _, _ in TESTS:
    w(f"\t\t{tid('cfglist', name)} = {{isa = XCConfigurationList; buildConfigurations = ({tid('debug', name)}, {tid('release', name)}, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};")
w("/* End XCConfigurationList section */")

w("\t};")
w(f"\trootObject = {PROJ} /* Project object */;")
w("}")

out_dir = os.path.join(ROOT, "SINotify.xcodeproj")
os.makedirs(out_dir, exist_ok=True)
with open(os.path.join(out_dir, "project.pbxproj"), "w") as fh:
    fh.write("\n".join(lines) + "\n")
print("wrote", os.path.join(out_dir, "project.pbxproj"))


# A shared scheme, so `xcodebuild test` and Xcode's Product > Test run both test targets.
def reference(target, name, product):
    return (f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" '
            f'BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:SINotify.xcodeproj"/>')


app_ref = reference(TARGET, "SINotify", "SINotify.app")
testables = "".join(
    f'<TestableReference skipped="NO" parallelizable="NO">{reference(tid("target", n), n, n + ".xctest")}</TestableReference>'
    for n, _, _, _ in TESTS)
scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables>{testables}</Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB">
    <BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release"/>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
"""
scheme_dir = os.path.join(out_dir, "xcshareddata", "xcschemes")
os.makedirs(scheme_dir, exist_ok=True)
with open(os.path.join(scheme_dir, "SINotify.xcscheme"), "w") as fh:
    fh.write(scheme)
