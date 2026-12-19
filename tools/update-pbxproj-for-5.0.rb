#!/usr/bin/env ruby
# update-pbxproj-for-5.0.rb — one-shot migration of iNetHack.xcodeproj to the
# NetHack 5.0.0 tree layout:
#
#   * drops file references for nethack/src or nethack/dat files that no
#     longer exist after `tools/sync-vendor.sh --clean` (e.g. mapglyph.c,
#     all *.lev/*.des, nhdat, news, ...)
#   * drops ALL nethack/dat resource references and re-adds the 5.0 runtime
#     dat set (help text, *.lua level scripts, makedefs-generated data files)
#   * adds new 5.0 src/*.c files to the nethack src group + Sources phase
#   * links nethack/lib/lua-5.4.8-ios/iphonesimulator/liblua-5.4.8.a
#     (build it first with tools/build-lua-ios.sh)
#
# Idempotent-ish: safe to re-run; it re-syncs dat/src membership to the tree.

require "xcodeproj"

ROOT = File.expand_path("..", __dir__)
Dir.chdir(ROOT)

proj = Xcodeproj::Project.open("iNetHack.xcodeproj")
target = proj.targets.find { |t| t.name == "iNetHack2" } or abort("no iNetHack2 target")
sources_phase = target.source_build_phase
resources_phase = target.resources_build_phase
frameworks_phase = target.frameworks_build_phase

# --- locate groups -----------------------------------------------------------
groups = proj.objects.select { |o| o.isa == "PBXGroup" }
src_group = groups.find { |g| g.display_name == "src" }
dat_group = groups.find { |g| g.display_name == "dat" }
include_group = groups.find { |g| g.display_name == "include" }
abort("no src/dat/include group") unless src_group && dat_group && include_group

# --- 1. remove stale nethack src/dat references ------------------------------
removed_src = removed_dat = 0
proj.files.select { |f| f.isa == "PBXFileReference" }.each do |f|
    path = f.real_path.to_s
    next unless path.include?("/nethack/src/") || path.include?("/nethack/dat/")
    stale = !File.exist?(path) || path.include?("/nethack/dat/")
    next unless stale
    target.build_phases.each do |phase|
        phase.files.select { |bf| bf.file_ref == f }.each { |bf| phase.remove_build_file(bf) }
    end
    f.remove_from_project
    if path.include?("/nethack/dat/")
        removed_dat += 1
    else
        removed_src += 1
    end
end
puts "removed #{removed_src} stale src refs, #{removed_dat} dat refs"

# --- 2. add 5.0 runtime dat files --------------------------------------------
runtime_dat = %w[
    help hh cmdhelp keyhelp history opthelp optmenu usagehlp wizhelp
    license symbols tribute
    data rumors oracles engrave epitaph bogusmon options
]
runtime_dat += Dir["nethack/dat/*.lua"].map { |p| File.basename(p) }.sort

have_dat = dat_group.files.compact.map { |f| f.display_name }
added_dat = 0
runtime_dat.uniq.each do |name|
    next if have_dat.include?(name)
    path = "nethack/dat/#{name}"
    abort("missing #{path}") unless File.exist?(path)
    ref = dat_group.new_file(path)
    ref.name = name
    resources_phase.add_file_reference(ref, true)
    added_dat += 1
end
puts "added #{added_dat} dat resource refs (total set: #{runtime_dat.uniq.size})"

# --- 2b. sync nethack/include headers (Xcode header maps need refs) ----------
removed_hdr = added_hdr = 0
include_group.children.compact.each do |f|
    next unless f.isa == "PBXFileReference"
    if !File.exist?(f.real_path.to_s)
        target.build_phases.each do |phase|
            phase.files.select { |bf| bf.file_ref == f }.each { |bf| phase.remove_build_file(bf) }
        end
        f.remove_from_project
        removed_hdr += 1
    end
end
have_hdr = include_group.children.compact.map { |f| f.display_name }
Dir["nethack/include/*.h"].sort.each do |path|
    name = File.basename(path)
    next if have_hdr.include?(name)
    # include group has path = nethack/include, so refs must be group-relative
    ref = include_group.new_file(name)
    ref.name = name
    added_hdr += 1
end
puts "headers: removed #{removed_hdr} stale, added #{added_hdr} missing"

# --- 3. add new 5.0 source files ---------------------------------------------
have_src = src_group.files.compact.map { |f| f.display_name }
added_src = 0
Dir["nethack/src/*.c"].sort.each do |path|
    name = File.basename(path)
    next if have_src.include?(name)
    ref = src_group.new_file(path)
    ref.name = name
    sources_phase.add_file_reference(ref, true)
    added_src += 1
end
puts "added #{added_src} src refs"

# --- 3b. app-side platform shim -------------------------------------------------
# Classes/PlatformImpl.m provides chdirx/whoami/nhuuid/explore-mode hooks that
# live in sys/unix/unixmain.c on desktop platforms.
if !proj.files.any? { |f| f.isa == "PBXFileReference" && f.path.to_s.end_with?("PlatformImpl.m") }
    classes_group = proj.objects.select { |o| o.isa == "PBXGroup" }.find { |x| x.display_name == "Classes" }
    # Classes group has path = Classes, so the ref must be group-relative
    ref = classes_group.new_file("PlatformImpl.m")
    ref.name = "PlatformImpl.m"
    sources_phase.add_file_reference(ref, true)
    puts "added Classes/PlatformImpl.m"
end

# --- 4. link liblua ------------------------------------------------------------
lua_path = "nethack/lib/lua-5.4.8-ios/$(PLATFORM_NAME)/liblua-5.4.8.a"
%w[iphonesimulator iphoneos macosx].each do |platform|
    path = lua_path.sub("$(PLATFORM_NAME)", platform)
    abort("build #{path} first (tools/build-lua-ios.sh all)") unless File.exist?(path)
end
already_linked = proj.files.any? do |f|
    f.isa == "PBXFileReference" && f.path.to_s == lua_path
end
unless already_linked
    lib_group = proj.main_group["lib"] || proj.main_group.new_group("lib", ".")
    ref = lib_group.files.find { |f| f.name.to_s == "liblua-5.4.8.a" }
    ref ||= lib_group.new_file(lua_path)
    ref.path = lua_path
    ref.name = "liblua-5.4.8.a"
    frameworks_phase.add_file_reference(ref, true) unless frameworks_phase.files_references.include?(ref)
    puts "linked #{lua_path}"
else
    puts "liblua already linked"
end

# Xcode links the .a via -llua-5.4.8, so the directory must be on the search path
target.build_configurations.each do |c|
    paths = c.build_settings["LIBRARY_SEARCH_PATHS"] || ["$(inherited)"]
    paths.delete("$(SRCROOT)/nethack/lib/lua-5.4.8-ios/iphonesimulator")
    entry = "$(SRCROOT)/nethack/lib/lua-5.4.8-ios/$(PLATFORM_NAME)"
    paths << entry unless paths.include?(entry)
    c.build_settings["LIBRARY_SEARCH_PATHS"] = paths
end
puts "LIBRARY_SEARCH_PATHS updated"

proj.save
puts "saved iNetHack.xcodeproj"