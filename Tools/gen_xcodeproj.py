#!/usr/bin/env python3
"""从 Sources/ 与 Resources/ 目录生成 BiliNano.xcodeproj（无需安装 XcodeGen）。

用法： python Tools/gen_xcodeproj.py
"""
import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "BiliNano"
SOURCES = os.path.join(ROOT, "Sources")
RESOURCES = os.path.join(ROOT, "Resources")
PROJECT_DIR = os.path.join(ROOT, NAME + ".xcodeproj")

DEPLOYMENT_TARGET = "17.0"
BUNDLE_ID = "com.yg.bilinano"


def uid(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()[:24].upper()


def collect(root_dir, suffix):
    found = []
    for base, dirs, files in os.walk(root_dir):
        dirs.sort()
        for name in sorted(files):
            if name.endswith(suffix):
                full = os.path.join(base, name)
                found.append(os.path.relpath(full, root_dir).replace(os.sep, "/"))
    return found


def quote(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def collect_bundles(root_dir, suffix):
    if not os.path.isdir(root_dir):
        return []
    return sorted(
        name for name in os.listdir(root_dir)
        if name.endswith(suffix) and os.path.isdir(os.path.join(root_dir, name))
    )


def group_tree(rel_files):
    tree = {"": {"files": [], "dirs": []}}
    for rel in rel_files:
        parts = rel.split("/")
        current = ""
        for part in parts[:-1]:
            key = current + "/" + part if current else part
            if key not in tree:
                tree[key] = {"files": [], "dirs": []}
                tree[current]["dirs"].append(key)
            current = key
        tree[current]["files"].append(rel)
    return tree


def main():
    swift_files = collect(SOURCES, ".swift")
    asset_files = collect_bundles(RESOURCES, ".xcassets")

    if not swift_files:
        print("没有找到 Swift 源文件")
        return 1

    main_group = uid("group:main")
    sources_group = uid("group:Sources")
    resources_group = uid("group:Resources")
    products_group = uid("group:Products")
    target = uid("target:" + NAME)
    project = uid("project:" + NAME)
    product_ref = uid("product:" + NAME)
    sources_phase = uid("phase:sources")
    frameworks_phase = uid("phase:frameworks")
    resources_phase = uid("phase:resources")
    project_cfg_list = uid("cfglist:project")
    target_cfg_list = uid("cfglist:target")

    build_files = []
    file_refs = []
    sources_entries = []
    resources_entries = []
    group_children = {"": []}

    def add_file(rel, group_key, phase):
        ref = uid("file:" + rel)
        build = uid("build:" + rel)
        name = rel.split("/")[-1]
        file_refs.append(
            "\t\t" + ref + " /* " + name + " */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = " + quote(name) + "; sourceTree = \"<group>\"; };"
        )
        build_files.append(
            "\t\t" + build + " /* " + name + " in Sources */ = {isa = PBXBuildFile; fileRef = " + ref + " /* " + name + " */; };"
        )
        sources_entries.append("\t\t\t\t" + build + " /* " + name + " in Sources */,")
        group_children.setdefault(group_key, []).append(ref + " /* " + name + " */")

    tree = group_tree(swift_files)
    group_children[""] = []
    for key in tree:
        group_children.setdefault(key, [])
    for key, node in tree.items():
        for rel in node["files"]:
            add_file(rel, key, "sources")
        for child in node["dirs"]:
            group_children[key].append(uid("group:src:" + child) + " /* " + child.split("/")[-1] + " */")

    asset_ref = None
    group_children.setdefault("Resources", [])
    for name in asset_files:
        asset_ref = uid("file:asset:" + name)
        file_refs.append(
            "\t\t" + asset_ref + " /* " + name + " */ = {isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = " + quote(name) + "; sourceTree = \"<group>\"; };"
        )
        asset_build = uid("build:asset:" + name)
        build_files.append(
            "\t\t" + asset_build + " /* " + name + " in Resources */ = {isa = PBXBuildFile; fileRef = " + asset_ref + " /* " + name + " */; };"
        )
        resources_entries.append("\t\t\t\t" + asset_build + " /* " + name + " in Resources */,")
        group_children["Resources"].append(asset_ref + " /* " + name + " */")

    plist_path = os.path.join(RESOURCES, "Info.plist")
    if os.path.isfile(plist_path):
        plist_ref = uid("file:Info.plist")
        file_refs.append(
            "\t\t" + plist_ref + " /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; };"
        )
        group_children["Resources"].append(plist_ref + " /* Info.plist */")

    file_refs.append(
        "\t\t" + product_ref + " /* " + NAME + ".app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = " + quote(NAME + ".app") + "; sourceTree = BUILT_PRODUCTS_DIR; };"
    )

    groups = []
    for key in sorted(tree):
        group_uid = sources_group if key == "" else uid("group:src:" + key)
        path = "Sources" if key == "" else key.split("/")[-1]
        children = "\n".join("\t\t\t\t" + item + "," for item in group_children.get(key, []))
        groups.append(
            "\t\t" + group_uid + " /* " + path + " */ = {\n"
            "\t\t\tisa = PBXGroup;\n"
            "\t\t\tchildren = (\n" + children + "\n\t\t\t);\n"
            "\t\t\tpath = " + quote(path) + ";\n"
            "\t\t\tsourceTree = \"<group>\";\n"
            "\t\t};"
        )

    resources_children = "\n".join("\t\t\t\t" + item + "," for item in group_children.get("Resources", []))
    groups.append(
        "\t\t" + resources_group + " /* Resources */ = {\n"
        "\t\t\tisa = PBXGroup;\n"
        "\t\t\tchildren = (\n" + resources_children + "\n\t\t\t);\n"
        "\t\t\tpath = Resources;\n"
        "\t\t\tsourceTree = \"<group>\";\n"
        "\t\t};"
    )
    groups.append(
        "\t\t" + products_group + " /* Products */ = {\n"
        "\t\t\tisa = PBXGroup;\n"
        "\t\t\tchildren = (\n\t\t\t\t" + product_ref + " /* " + NAME + ".app */,\n\t\t\t);\n"
        "\t\t\tname = Products;\n"
        "\t\t\tsourceTree = \"<group>\";\n"
        "\t\t};"
    )
    groups.append(
        "\t\t" + main_group + " = {\n"
        "\t\t\tisa = PBXGroup;\n"
        "\t\t\tchildren = (\n"
        "\t\t\t\t" + sources_group + " /* Sources */,\n"
        "\t\t\t\t" + resources_group + " /* Resources */,\n"
        "\t\t\t\t" + products_group + " /* Products */,\n"
        "\t\t\t);\n"
        "\t\t\tsourceTree = \"<group>\";\n"
        "\t\t};"
    )

    common = [
        "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;",
        "CODE_SIGN_STYLE = Automatic;",
        "CURRENT_PROJECT_VERSION = 1;",
        "ENABLE_PREVIEWS = NO;",
        "GENERATE_INFOPLIST_FILE = NO;",
        "INFOPLIST_FILE = Resources/Info.plist;",
        "INFOPLIST_KEY_CFBundleDisplayName = \"Bilinano\";",
        "INFOPLIST_KEY_LSApplicationCategoryType = \"public.app-category.entertainment\";",
        "INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;",
        "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;",
        "INFOPLIST_KEY_UILaunchScreen_Generation = YES;",
        "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = \"UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight\";",
        "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = \"UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight\";",
        "LD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\");",
        "MARKETING_VERSION = 1.0;",
        "PRODUCT_BUNDLE_IDENTIFIER = " + BUNDLE_ID + ";",
        "PRODUCT_NAME = \"$(TARGET_NAME)\";",
        "SWIFT_EMIT_LOC_STRINGS = YES;",
        "SWIFT_VERSION = 5.0;",
        "TARGETED_DEVICE_FAMILY = \"1,2\";",
    ]

    project_debug = [
        "ALWAYS_SEARCH_USER_PATHS = NO;",
        "CLANG_ENABLE_MODULES = YES;",
        "CLANG_ENABLE_OBJC_ARC = YES;",
        "COPY_PHASE_STRIP = NO;",
        "DEBUG_INFORMATION_FORMAT = dwarf;",
        "ENABLE_TESTABILITY = YES;",
        "GCC_C_LANGUAGE_STANDARD = gnu17;",
        "GCC_OPTIMIZATION_LEVEL = 0;",
        "IPHONEOS_DEPLOYMENT_TARGET = " + DEPLOYMENT_TARGET + ";",
        "MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;",
        "ONLY_ACTIVE_ARCH = YES;",
        "SDKROOT = iphoneos;",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS = \"DEBUG $(inherited)\";",
        "SWIFT_OPTIMIZATION_LEVEL = \"-Onone\";",
    ]
    project_release = [
        "ALWAYS_SEARCH_USER_PATHS = NO;",
        "CLANG_ENABLE_MODULES = YES;",
        "CLANG_ENABLE_OBJC_ARC = YES;",
        "COPY_PHASE_STRIP = NO;",
        "DEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";",
        "ENABLE_NS_ASSERTIONS = NO;",
        "GCC_C_LANGUAGE_STANDARD = gnu17;",
        "IPHONEOS_DEPLOYMENT_TARGET = " + DEPLOYMENT_TARGET + ";",
        "MTL_ENABLE_DEBUG_INFO = NO;",
        "SDKROOT = iphoneos;",
        "SWIFT_COMPILATION_MODE = wholemodule;",
        "SWIFT_OPTIMIZATION_LEVEL = \"-O\";",
        "VALIDATE_PRODUCT = YES;",
    ]

    def config(uid_value, name, settings):
        body = "\n".join("\t\t\t\t" + line for line in settings)
        return (
            "\t\t" + uid_value + " /* " + name + " */ = {\n"
            "\t\t\tisa = XCBuildConfiguration;\n"
            "\t\t\tbuildSettings = {\n" + body + "\n\t\t\t};\n"
            "\t\t\tname = " + name + ";\n"
            "\t\t};"
        )

    configurations = [
        config(uid("cfg:project:debug"), "Debug", project_debug),
        config(uid("cfg:project:release"), "Release", project_release),
        config(uid("cfg:target:debug"), "Debug", common),
        config(uid("cfg:target:release"), "Release", common + ["SWIFT_COMPILATION_MODE = wholemodule;"]),
    ]

    cfg_lists = [
        "\t\t" + project_cfg_list + " /* Build configuration list for PBXProject */ = {\n"
        "\t\t\tisa = XCConfigurationList;\n"
        "\t\t\tbuildConfigurations = (\n"
        "\t\t\t\t" + uid("cfg:project:debug") + " /* Debug */,\n"
        "\t\t\t\t" + uid("cfg:project:release") + " /* Release */,\n"
        "\t\t\t);\n"
        "\t\t\tdefaultConfigurationIsVisible = 0;\n"
        "\t\t\tdefaultConfigurationName = Release;\n"
        "\t\t};",
        "\t\t" + target_cfg_list + " /* Build configuration list for PBXNativeTarget */ = {\n"
        "\t\t\tisa = XCConfigurationList;\n"
        "\t\t\tbuildConfigurations = (\n"
        "\t\t\t\t" + uid("cfg:target:debug") + " /* Debug */,\n"
        "\t\t\t\t" + uid("cfg:target:release") + " /* Release */,\n"
        "\t\t\t);\n"
        "\t\t\tdefaultConfigurationIsVisible = 0;\n"
        "\t\t\tdefaultConfigurationName = Release;\n"
        "\t\t};",
    ]

    sources_body = "\n".join(sources_entries)
    resources_body = "\n".join(resources_entries)

    phases = [
        "\t\t" + sources_phase + " /* Sources */ = {\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n" + sources_body + "\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};",
        "\t\t" + frameworks_phase + " /* Frameworks */ = {\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};",
        "\t\t" + resources_phase + " /* Resources */ = {\n\t\t\tisa = PBXResourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n" + resources_body + "\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};",
    ]

    native_target = (
        "\t\t" + target + " /* " + NAME + " */ = {\n"
        "\t\t\tisa = PBXNativeTarget;\n"
        "\t\t\tbuildConfigurationList = " + target_cfg_list + " /* Build configuration list for PBXNativeTarget \"" + NAME + "\" */;\n"
        "\t\t\tbuildPhases = (\n"
        "\t\t\t\t" + sources_phase + " /* Sources */,\n"
        "\t\t\t\t" + frameworks_phase + " /* Frameworks */,\n"
        "\t\t\t\t" + resources_phase + " /* Resources */,\n"
        "\t\t\t);\n"
        "\t\t\tbuildRules = (\n\t\t\t);\n"
        "\t\t\tdependencies = (\n\t\t\t);\n"
        "\t\t\tname = " + NAME + ";\n"
        "\t\t\tproductName = " + NAME + ";\n"
        "\t\t\tproductReference = " + product_ref + " /* " + NAME + ".app */;\n"
        "\t\t\tproductType = \"com.apple.product-type.application\";\n"
        "\t\t};"
    )

    project_object = (
        "\t\t" + project + " /* Project object */ = {\n"
        "\t\t\tisa = PBXProject;\n"
        "\t\t\tattributes = {\n"
        "\t\t\t\tBuildIndependentTargetsInParallel = 1;\n"
        "\t\t\t\tLastSwiftUpdateCheck = 1600;\n"
        "\t\t\t\tLastUpgradeCheck = 1600;\n"
        "\t\t\t\tTargetAttributes = {\n"
        "\t\t\t\t\t" + target + " = {\n"
        "\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;\n"
        "\t\t\t\t\t};\n"
        "\t\t\t\t};\n"
        "\t\t\t};\n"
        "\t\t\tbuildConfigurationList = " + project_cfg_list + " /* Build configuration list for PBXProject \"" + NAME + "\" */;\n"
        "\t\t\tcompatibilityVersion = \"Xcode 14.0\";\n"
        "\t\t\tdevelopmentRegion = en;\n"
        "\t\t\thasScannedForEncodings = 0;\n"
        "\t\t\tknownRegions = (\n\t\t\t\ten,\n\t\t\t\tBase,\n\t\t\t);\n"
        "\t\t\tmainGroup = " + main_group + ";\n"
        "\t\t\tproductRefGroup = " + products_group + " /* Products */;\n"
        "\t\t\tprojectDirPath = \"\";\n"
        "\t\t\tprojectRoot = \"\";\n"
        "\t\t\ttargets = (\n\t\t\t\t" + target + " /* " + NAME + " */,\n\t\t\t);\n"
        "\t\t};"
    )

    sections = [
        ("PBXBuildFile", build_files),
        ("PBXFileReference", file_refs),
        ("PBXFrameworksBuildPhase", [phases[1]]),
        ("PBXGroup", groups),
        ("PBXNativeTarget", [native_target]),
        ("PBXProject", [project_object]),
        ("PBXResourcesBuildPhase", [phases[2]]),
        ("PBXSourcesBuildPhase", [phases[0]]),
        ("XCBuildConfiguration", configurations),
        ("XCConfigurationList", cfg_lists),
    ]

    lines = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 56;", "\tobjects = {", ""]
    for name, entries in sections:
        lines.append("/* Begin " + name + " section */")
        lines.extend(entries)
        lines.append("/* End " + name + " section */")
        lines.append("")
    lines.append("\t};")
    lines.append("\trootObject = " + project + " /* Project object */;")
    lines.append("}")
    lines.append("")

    os.makedirs(PROJECT_DIR, exist_ok=True)
    with open(os.path.join(PROJECT_DIR, "project.pbxproj"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines))

    scheme_dir = os.path.join(PROJECT_DIR, "xcshareddata", "xcschemes")
    os.makedirs(scheme_dir, exist_ok=True)
    with open(os.path.join(scheme_dir, NAME + ".xcscheme"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(scheme_xml(target, product_ref))

    print("生成完成：" + os.path.join(PROJECT_DIR, "project.pbxproj"))
    print("Swift 文件：" + str(len(swift_files)) + "，资源：" + str(len(asset_files)))
    return 0


def scheme_xml(target, product_ref):
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Scheme LastUpgradeVersion="1600" version="1.7">\n'
        '  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">\n'
        '    <BuildActionEntries>\n'
        '      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">\n'
        '        <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="' + target + '" BuildableName="BiliNano.app" BlueprintName="BiliNano" ReferencedContainer="container:BiliNano.xcodeproj"/>\n'
        '      </BuildActionEntry>\n'
        '    </BuildActionEntries>\n'
        '  </BuildAction>\n'
        '  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">\n'
        '    <BuildableProductRunnable runnableDebuggingMode="0">\n'
        '      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="' + target + '" BuildableName="BiliNano.app" BlueprintName="BiliNano" ReferencedContainer="container:BiliNano.xcodeproj"/>\n'
        '    </BuildableProductRunnable>\n'
        '  </LaunchAction>\n'
        '  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">\n'
        '    <BuildableProductRunnable runnableDebuggingMode="0">\n'
        '      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="' + target + '" BuildableName="BiliNano.app" BlueprintName="BiliNano" ReferencedContainer="container:BiliNano.xcodeproj"/>\n'
        '    </BuildableProductRunnable>\n'
        '  </ProfileAction>\n'
        '  <AnalyzeAction buildConfiguration="Debug"/>\n'
        '  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>\n'
        '</Scheme>\n'
    )


if __name__ == "__main__":
    sys.exit(main())
