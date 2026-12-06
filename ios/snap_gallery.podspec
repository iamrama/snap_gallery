#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint snap_gallery.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'snap_gallery'
  s.version          = '0.1.1'
  s.summary          = 'Customizable photo and video picker for Flutter.'
  s.description      = <<-DESC
SnapGallery: an Instagram-inspired custom gallery (PhotoKit) and a system picker
(PHPickerViewController) behind one Dart API. No network access, no tracking.
                       DESC
  s.homepage         = 'https://iamrama.co.in/'
  s.license          = { :type => 'Apache-2.0', :file => '../LICENSE' }
  s.author           = { 'SnapGallery contributors' => 'https://github.com/iamrama/snap_gallery' }
  s.source           = { :path => '.' }
  s.source_files = 'snap_gallery/Sources/snap_gallery/**/*.swift'
  s.dependency 'Flutter'
  s.platform = :ios, '14.0'
  s.frameworks = 'Photos', 'PhotosUI', 'AVFoundation', 'UniformTypeIdentifiers'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  s.resource_bundles = {'snap_gallery_privacy' => ['snap_gallery/Sources/snap_gallery/PrivacyInfo.xcprivacy']}
end
