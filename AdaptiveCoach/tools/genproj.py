#!/usr/bin/env python3
"""Génère AdaptiveCoach.xcodeproj (format Xcode 16+, dossiers synchronisés).

Usage (depuis le dossier AdaptiveCoach) : python3 tools/genproj.py .
Les fichiers .swift ajoutés dans un dossier existant sont compilés automatiquement par Xcode :
ce script n'est à relancer que pour ajouter un dossier, une cible ou modifier un réglage de compilation.
"""
import os, sys

root = sys.argv[1]
n = [0]
def oid():
    n[0] += 1
    return "AC%022X" % n[0]

HEALTH_SHARE = "Adaptive Coach lit votre sommeil, votre VFC, votre FC de repos, votre VO2 max et vos entraînements pour calculer votre récupération et adapter vos séances. Les données restent sur vos appareils."
HEALTH_UPDATE = "Adaptive Coach enregistre vos séances (musculation, cardio, préparation opérationnelle) dans Apple Santé."

# --- Dossiers synchronisés
sync = {}
for name, path in [("Core", "Shared/Core"), ("UI", "Shared/UI"), ("Platform", "Shared/Platform"),
                   ("LiveActivity", "Shared/LiveActivity"), ("Widget", "Shared/Widget"), ("Intents", "Shared/Intents"),
                   ("iOS", "iOS"), ("Watch", "Watch"), ("Widgets", "Widgets"), ("WatchWidgets", "WatchWidgets")]:
    sync[name] = (oid(), path.split("/")[-1])

project_id = oid()
main_group = oid(); shared_group = oid(); config_group = oid(); products_group = oid()
config_files = sorted(os.listdir(os.path.join(root, "Config")))
config_refs = {f: oid() for f in config_files}

targets = [
    dict(key="app", name="AdaptiveCoach", product="AdaptiveCoach.app", ptype="com.apple.product-type.application",
         ftype="wrapper.application", groups=["Core", "UI", "Platform", "LiveActivity", "Intents", "iOS"]),
    dict(key="watch", name="AdaptiveCoachWatch", product="AdaptiveCoachWatch.app", ptype="com.apple.product-type.application",
         ftype="wrapper.application", groups=["Core", "UI", "Platform", "Intents", "Watch"]),
    dict(key="widgets", name="AdaptiveCoachWidgets", product="AdaptiveCoachWidgets.appex", ptype="com.apple.product-type.app-extension",
         ftype="wrapper.app-extension", groups=["Core", "UI", "Widget", "LiveActivity", "Intents", "Widgets"]),
    dict(key="complications", name="AdaptiveCoachComplications", product="AdaptiveCoachComplications.appex",
         ptype="com.apple.product-type.app-extension", ftype="wrapper.app-extension", groups=["Core", "UI", "Widget", "Intents", "WatchWidgets"]),
]
T = {t["key"]: t for t in targets}
for t in targets:
    t.update(id=oid(), ref=oid(), sources=oid(), frameworks=oid(), resources=oid(), cfglist=oid(), debug=oid(), release=oid())

# Copies (embed)
embeds = {
    "app": [("Embed Foundation Extensions", "", 13, ["widgets"]), ("Embed Watch Content", "$(CONTENTS_FOLDER_PATH)/Watch", 16, ["watch"])],
    "watch": [("Embed Foundation Extensions", "", 13, ["complications"])],
}
embed_phases = {}
for k, lst in embeds.items():
    embed_phases[k] = []
    for (nm, dst, spec, items) in lst:
        embed_phases[k].append(dict(id=oid(), name=nm, dst=dst, spec=spec, files=[(oid(), T[i]) for i in items]))
deps = {"app": ["watch", "widgets"], "watch": ["complications"]}
dep_objs = {k: [(oid(), oid(), T[d]) for d in v] for k, v in deps.items()}

proj_debug, proj_release, proj_cfglist = oid(), oid(), oid()

def common(kind):
    base = {
        "CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "DEVELOPMENT_TEAM": '""', "MARKETING_VERSION": "1.0",
        "PRODUCT_NAME": '"$(TARGET_NAME)"', "SWIFT_VERSION": "5.0", "SWIFT_EMIT_LOC_STRINGS": "YES", "ENABLE_PREVIEWS": "YES",
        "GENERATE_INFOPLIST_FILE": "YES",
    }
    if kind == "app":
        base.update({
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
            "CODE_SIGN_ENTITLEMENTS": "Config/AdaptiveCoach.entitlements", "INFOPLIST_FILE": '"Config/AdaptiveCoach-Info.plist"',
            "INFOPLIST_KEY_CFBundleDisplayName": '"Adaptive Coach"',
            "INFOPLIST_KEY_LSApplicationCategoryType": '"public.app-category.healthcare-fitness"',
            "INFOPLIST_KEY_NSHealthShareUsageDescription": '"%s"' % HEALTH_SHARE,
            "INFOPLIST_KEY_NSHealthUpdateUsageDescription": '"%s"' % HEALTH_UPDATE,
            "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
            "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
            "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
            "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait",
            "IPHONEOS_DEPLOYMENT_TARGET": "18.0", "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", )',
            "PRODUCT_BUNDLE_IDENTIFIER": "fr.yannouh.adaptivecoach", "SDKROOT": "iphoneos",
            "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"', "SUPPORTS_MACCATALYST": "NO",
            "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO", "SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD": "NO", "TARGETED_DEVICE_FAMILY": "1",
        })
    elif kind == "watch":
        base.update({
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            "CODE_SIGN_ENTITLEMENTS": "Config/Watch.entitlements", "INFOPLIST_FILE": '"Config/Watch-Info.plist"',
            "INFOPLIST_KEY_CFBundleDisplayName": '"Adaptive Coach"',
            "INFOPLIST_KEY_NSHealthShareUsageDescription": '"%s"' % HEALTH_SHARE,
            "INFOPLIST_KEY_NSHealthUpdateUsageDescription": '"%s"' % HEALTH_UPDATE,
            "INFOPLIST_KEY_UISupportedInterfaceOrientations": '"UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown"',
            "INFOPLIST_KEY_WKCompanionAppBundleIdentifier": "fr.yannouh.adaptivecoach",
            "INFOPLIST_KEY_WKRunsIndependentlyOfCompanionApp": "NO",
            "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", )',
            "PRODUCT_BUNDLE_IDENTIFIER": "fr.yannouh.adaptivecoach.watchkitapp", "SDKROOT": "watchos", "SKIP_INSTALL": "YES",
            "SUPPORTED_PLATFORMS": '"watchos watchsimulator"', "TARGETED_DEVICE_FAMILY": "4", "WATCHOS_DEPLOYMENT_TARGET": "26.0",
        })
    elif kind == "widgets":
        base.update({
            "CODE_SIGN_ENTITLEMENTS": "Config/Widgets.entitlements", "INFOPLIST_FILE": '"Config/Widgets-Info.plist"',
            "INFOPLIST_KEY_CFBundleDisplayName": '"Adaptive Coach"', "INFOPLIST_KEY_NSHumanReadableCopyright": '""',
            "IPHONEOS_DEPLOYMENT_TARGET": "18.0",
            "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks", )',
            "PRODUCT_BUNDLE_IDENTIFIER": "fr.yannouh.adaptivecoach.widgets", "SDKROOT": "iphoneos", "SKIP_INSTALL": "YES",
            "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"', "TARGETED_DEVICE_FAMILY": "1",
        })
    else:
        base.update({
            "CODE_SIGN_ENTITLEMENTS": "Config/WatchWidgets.entitlements", "INFOPLIST_FILE": '"Config/WatchWidgets-Info.plist"',
            "INFOPLIST_KEY_CFBundleDisplayName": '"Adaptive Coach"', "INFOPLIST_KEY_NSHumanReadableCopyright": '""',
            "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks", )',
            "PRODUCT_BUNDLE_IDENTIFIER": "fr.yannouh.adaptivecoach.watchkitapp.complications", "SDKROOT": "watchos", "SKIP_INSTALL": "YES",
            "SUPPORTED_PLATFORMS": '"watchos watchsimulator"', "TARGETED_DEVICE_FAMILY": "4", "WATCHOS_DEPLOYMENT_TARGET": "26.0",
        })
    return base

PROJECT_COMMON = {
    "ALWAYS_SEARCH_USER_PATHS": "NO", "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES", "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES", "CLANG_ENABLE_OBJC_WEAK": "YES",
    "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE", "COPY_PHASE_STRIP": "NO", "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES", "GCC_C_LANGUAGE_STANDARD": "gnu17", "GCC_NO_COMMON_BLOCKS": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "18.0", "WATCHOS_DEPLOYMENT_TARGET": "26.0", "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
}
DEBUG_EXTRA = {"DEBUG_INFORMATION_FORMAT": "dwarf", "ENABLE_TESTABILITY": "YES", "GCC_OPTIMIZATION_LEVEL": "0",
               "GCC_PREPROCESSOR_DEFINITIONS": '("DEBUG=1", "$(inherited)", )', "ONLY_ACTIVE_ARCH": "YES",
               "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '"DEBUG $(inherited)"', "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"'}
RELEASE_EXTRA = {"DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"', "ENABLE_NS_ASSERTIONS": "NO", "SWIFT_COMPILATION_MODE": "wholemodule",
                 "VALIDATE_PRODUCT": "YES"}

def settings(d, indent="\t\t\t\t"):
    return "".join(f"{indent}{k} = {v};\n" for k, v in sorted(d.items()))

out = []
w = out.append
w("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n\n")

w("/* Begin PBXBuildFile section */\n")
for k, phases in embed_phases.items():
    for ph in phases:
        for bid, t in ph["files"]:
            w(f'\t\t{bid} /* {t["product"]} in {ph["name"]} */ = {{isa = PBXBuildFile; fileRef = {t["ref"]} /* {t["product"]} */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};\n')
w("/* End PBXBuildFile section */\n\n")

w("/* Begin PBXContainerItemProxy section */\n")
for k, lst in dep_objs.items():
    for dep_id, proxy_id, t in lst:
        w(f'\t\t{proxy_id} /* PBXContainerItemProxy */ = {{\n\t\t\tisa = PBXContainerItemProxy;\n\t\t\tcontainerPortal = {project_id} /* Project object */;\n\t\t\tproxyType = 1;\n\t\t\tremoteGlobalIDString = {t["id"]};\n\t\t\tremoteInfo = {t["name"]};\n\t\t}};\n')
w("/* End PBXContainerItemProxy section */\n\n")

w("/* Begin PBXCopyFilesBuildPhase section */\n")
for k, phases in embed_phases.items():
    for ph in phases:
        files = "".join(f'\t\t\t\t{bid} /* {t["product"]} in {ph["name"]} */,\n' for bid, t in ph["files"])
        dst = f'"{ph["dst"]}"' if ph["dst"] else '""'
        w(f'\t\t{ph["id"]} /* {ph["name"]} */ = {{\n\t\t\tisa = PBXCopyFilesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tdstPath = {dst};\n\t\t\tdstSubfolderSpec = {ph["spec"]};\n\t\t\tfiles = (\n{files}\t\t\t);\n\t\t\tname = "{ph["name"]}";\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n')
w("/* End PBXCopyFilesBuildPhase section */\n\n")

w("/* Begin PBXFileReference section */\n")
for t in targets:
    w(f'\t\t{t["ref"]} /* {t["product"]} */ = {{isa = PBXFileReference; explicitFileType = "{t["ftype"]}"; includeInIndex = 0; path = {t["product"]}; sourceTree = BUILT_PRODUCTS_DIR; }};\n')
for f, rid in config_refs.items():
    ft = "text.plist.entitlements" if f.endswith(".entitlements") else "text.plist.xml"
    w(f'\t\t{rid} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = {ft}; path = "{f}"; sourceTree = "<group>"; }};\n')
w("/* End PBXFileReference section */\n\n")

w("/* Begin PBXFileSystemSynchronizedRootGroup section */\n")
for name, (gid, path) in sync.items():
    w(f'\t\t{gid} /* {path} */ = {{\n\t\t\tisa = PBXFileSystemSynchronizedRootGroup;\n\t\t\tpath = {path};\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
w("/* End PBXFileSystemSynchronizedRootGroup section */\n\n")

w("/* Begin PBXFrameworksBuildPhase section */\n")
for t in targets:
    w(f'\t\t{t["frameworks"]} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n')
w("/* End PBXFrameworksBuildPhase section */\n\n")

w("/* Begin PBXGroup section */\n")
shared_children = "".join(f'\t\t\t\t{sync[k][0]} /* {sync[k][1]} */,\n' for k in ["Core", "UI", "Platform", "LiveActivity", "Widget", "Intents"])
top_children = "".join(f'\t\t\t\t{sync[k][0]} /* {sync[k][1]} */,\n' for k in ["iOS", "Watch", "Widgets", "WatchWidgets"])
w(f'\t\t{main_group} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{shared_group} /* Shared */,\n{top_children}\t\t\t\t{config_group} /* Config */,\n\t\t\t\t{products_group} /* Products */,\n\t\t\t);\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
w(f'\t\t{shared_group} /* Shared */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{shared_children}\t\t\t);\n\t\t\tpath = Shared;\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
cfg_children = "".join(f'\t\t\t\t{rid} /* {f} */,\n' for f, rid in config_refs.items())
w(f'\t\t{config_group} /* Config */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{cfg_children}\t\t\t);\n\t\t\tpath = Config;\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
prod_children = "".join(f'\t\t\t\t{t["ref"]} /* {t["product"]} */,\n' for t in targets)
w(f'\t\t{products_group} /* Products */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{prod_children}\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
w("/* End PBXGroup section */\n\n")

w("/* Begin PBXNativeTarget section */\n")
for t in targets:
    phases = [f'{t["sources"]} /* Sources */', f'{t["frameworks"]} /* Frameworks */', f'{t["resources"]} /* Resources */']
    phases += [f'{p["id"]} /* {p["name"]} */' for p in embed_phases.get(t["key"], [])]
    ph = "".join(f"\t\t\t\t{p},\n" for p in phases)
    dp = "".join(f'\t\t\t\t{d[0]} /* PBXTargetDependency */,\n' for d in dep_objs.get(t["key"], []))
    gs = "".join(f'\t\t\t\t{sync[g][0]} /* {sync[g][1]} */,\n' for g in t["groups"])
    w(f'\t\t{t["id"]} /* {t["name"]} */ = {{\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = {t["cfglist"]};\n\t\t\tbuildPhases = (\n{ph}\t\t\t);\n\t\t\tbuildRules = (\n\t\t\t);\n\t\t\tdependencies = (\n{dp}\t\t\t);\n\t\t\tfileSystemSynchronizedGroups = (\n{gs}\t\t\t);\n\t\t\tname = {t["name"]};\n\t\t\tpackageProductDependencies = (\n\t\t\t);\n\t\t\tproductName = {t["name"]};\n\t\t\tproductReference = {t["ref"]} /* {t["product"]} */;\n\t\t\tproductType = "{t["ptype"]}";\n\t\t}};\n')
w("/* End PBXNativeTarget section */\n\n")

w("/* Begin PBXProject section */\n")
ta = "".join(f'\t\t\t\t\t{t["id"]} = {{\n\t\t\t\t\t\tCreatedOnToolsVersion = 26.0;\n\t\t\t\t\t}};\n' for t in targets)
tl = "".join(f'\t\t\t\t{t["id"]} /* {t["name"]} */,\n' for t in targets)
w(f'\t\t{project_id} /* Project object */ = {{\n\t\t\tisa = PBXProject;\n\t\t\tattributes = {{\n\t\t\t\tBuildIndependentTargetsInParallel = 1;\n\t\t\t\tLastSwiftUpdateCheck = 2600;\n\t\t\t\tLastUpgradeCheck = 2600;\n\t\t\t\tTargetAttributes = {{\n{ta}\t\t\t\t}};\n\t\t\t}};\n\t\t\tbuildConfigurationList = {proj_cfglist};\n\t\t\tdevelopmentRegion = fr;\n\t\t\thasScannedForEncodings = 0;\n\t\t\tknownRegions = (\n\t\t\t\tfr,\n\t\t\t\tBase,\n\t\t\t);\n\t\t\tmainGroup = {main_group};\n\t\t\tminimizedProjectReferenceProxies = 1;\n\t\t\tpreferredProjectObjectVersion = 77;\n\t\t\tproductRefGroup = {products_group} /* Products */;\n\t\t\tprojectDirPath = "";\n\t\t\tprojectRoot = "";\n\t\t\ttargets = (\n{tl}\t\t\t);\n\t\t}};\n')
w("/* End PBXProject section */\n\n")

for sect, key in [("PBXResourcesBuildPhase", "resources"), ("PBXSourcesBuildPhase", "sources")]:
    w(f"/* Begin {sect} section */\n")
    label = "Resources" if key == "resources" else "Sources"
    for t in targets:
        w(f'\t\t{t[key]} /* {label} */ = {{\n\t\t\tisa = {sect};\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n')
    w(f"/* End {sect} section */\n\n")

w("/* Begin PBXTargetDependency section */\n")
for k, lst in dep_objs.items():
    for dep_id, proxy_id, t in lst:
        w(f'\t\t{dep_id} /* PBXTargetDependency */ = {{\n\t\t\tisa = PBXTargetDependency;\n\t\t\ttarget = {t["id"]} /* {t["name"]} */;\n\t\t\ttargetProxy = {proxy_id} /* PBXContainerItemProxy */;\n\t\t}};\n')
w("/* End PBXTargetDependency section */\n\n")

w("/* Begin XCBuildConfiguration section */\n")
w(f'\t\t{proj_debug} /* Debug */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{settings({**PROJECT_COMMON, **DEBUG_EXTRA})}\t\t\t}};\n\t\t\tname = Debug;\n\t\t}};\n')
w(f'\t\t{proj_release} /* Release */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{settings({**PROJECT_COMMON, **RELEASE_EXTRA})}\t\t\t}};\n\t\t\tname = Release;\n\t\t}};\n')
for t in targets:
    for cfg in ["debug", "release"]:
        w(f'\t\t{t[cfg]} /* {cfg.capitalize()} */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{settings(common(t["key"]))}\t\t\t}};\n\t\t\tname = {cfg.capitalize()};\n\t\t}};\n')
w("/* End XCBuildConfiguration section */\n\n")

w("/* Begin XCConfigurationList section */\n")
w(f'\t\t{proj_cfglist} /* Build configuration list for PBXProject "AdaptiveCoach" */ = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n\t\t\t\t{proj_debug} /* Debug */,\n\t\t\t\t{proj_release} /* Release */,\n\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t}};\n')
for t in targets:
    w(f'\t\t{t["cfglist"]} /* Build configuration list for PBXNativeTarget "{t["name"]}" */ = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n\t\t\t\t{t["debug"]} /* Debug */,\n\t\t\t\t{t["release"]} /* Release */,\n\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t}};\n')
w("/* End XCConfigurationList section */\n")
w(f"\t}};\n\trootObject = {project_id} /* Project object */;\n}}\n")

proj_dir = os.path.join(root, "AdaptiveCoach.xcodeproj")
os.makedirs(os.path.join(proj_dir, "project.xcworkspace"), exist_ok=True)
os.makedirs(os.path.join(proj_dir, "xcshareddata", "xcschemes"), exist_ok=True)
open(os.path.join(proj_dir, "project.pbxproj"), "w").write("".join(out))
open(os.path.join(proj_dir, "project.xcworkspace", "contents.xcworkspacedata"), "w").write(
    '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace\n   version = "1.0">\n   <FileRef\n      location = "self:">\n   </FileRef>\n</Workspace>\n')

def scheme(t):
    ref = f'''            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{t["id"]}"
               BuildableName = "{t["product"]}"
               BlueprintName = "{t["name"]}"
               ReferencedContainer = "container:AdaptiveCoach.xcodeproj">
            </BuildableReference>'''
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
{ref}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{ref.replace("            ", "            ")}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''
open(os.path.join(proj_dir, "xcshareddata", "xcschemes", "AdaptiveCoach.xcscheme"), "w").write(scheme(T["app"]))
open(os.path.join(proj_dir, "xcshareddata", "xcschemes", "AdaptiveCoachWatch.xcscheme"), "w").write(scheme(T["watch"]))
print("ok", n[0], "objets")
