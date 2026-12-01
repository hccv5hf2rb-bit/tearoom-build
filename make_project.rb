#!/usr/bin/env ruby
# 生成 TeaRoomApp.xcodeproj（在 macOS 上也可重复执行）
# 用法：ruby make_project.rb
require 'xcodeproj'
require 'fileutils'

root = File.expand_path(__dir__)
proj_path = File.join(root, 'TeaRoomApp.xcodeproj')
FileUtils.rm_rf(proj_path) if Dir.exist?(proj_path)

project = Xcodeproj::Project.new(proj_path)
project.root_object.attributes['LastUpgradeCheck'] = '1500'
project.root_object.known_regions = ['zh-Hans', 'en', 'Base']

target = project.new_target(:application, 'TeaRoom', :ios, '16.0')

# 清掉 gem 自动加的 Foundation.framework 引用（Swift 会自动链接，且它写死了 SDK 版本路径）
target.frameworks_build_phase.files.to_a.each(&:remove_from_project)
project.files.select { |f| f.path.to_s.end_with?('.framework') }.each(&:remove_from_project)

group = project.main_group.new_group('TeaRoom', 'TeaRoom')
swift_files = Dir.glob(File.join(root, 'TeaRoom', '*.swift')).sort.map { |f| File.basename(f) }
refs = swift_files.map { |name| group.new_file(name) }
target.add_file_references(refs)

# Info.plist 只入组，不进 Resources
group.new_file('Info.plist')

# 图标资源
assets = group.new_file('Assets.xcassets')
target.add_resources([assets])

settings = {
  'PRODUCT_NAME' => '$(TARGET_NAME)',
  'PRODUCT_BUNDLE_IDENTIFIER' => 'com.yizhan.tearoom',
  'INFOPLIST_FILE' => 'TeaRoom/Info.plist',
  'GENERATE_INFOPLIST_FILE' => 'NO',
  'IPHONEOS_DEPLOYMENT_TARGET' => '16.0',
  'SWIFT_VERSION' => '5.0',
  'TARGETED_DEVICE_FAMILY' => '1',
  'CODE_SIGN_STYLE' => 'Automatic',
  'DEVELOPMENT_TEAM' => '',
  'CURRENT_PROJECT_VERSION' => '1',
  'MARKETING_VERSION' => '1.0',
  'ENABLE_USER_SCRIPT_SANDBOXING' => 'NO',
  'SWIFT_EMIT_LOC_STRINGS' => 'YES',
  'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks',
  'SUPPORTS_MACCATALYST' => 'NO',
  'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD' => 'NO',
  'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon',
  'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => ''
}

target.build_configurations.each do |config|
  config.build_settings.merge!(settings)
  if config.name == 'Debug'
    config.build_settings['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone'
    config.build_settings['DEBUG_INFORMATION_FORMAT'] = 'dwarf'
  else
    config.build_settings['SWIFT_OPTIMIZATION_LEVEL'] = '-O'
    config.build_settings['DEBUG_INFORMATION_FORMAT'] = 'dwarf-with-dsym'
    config.build_settings['VALIDATE_PRODUCT'] = 'YES'
  end
end

project.build_configurations.each do |config|
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '16.0'
  config.build_settings['SDKROOT'] = 'iphoneos'
end

scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(target)
scheme.set_launch_target(target)
scheme.save_as(project.path, 'TeaRoom', true)

project.save
puts "已生成：#{proj_path}"
puts "源文件 #{swift_files.count} 个：#{swift_files.join(', ')}"
