Pod::Spec.new do |s|
  s.name             = "Sentalong"
  s.version          = "0.1.1"
  s.summary          = "Affiliate click tracking and referral attribution for Sentalong programs."
  s.description      = <<-DESC
    Thin client over Sentalong's tracking API: capture partner clicks from
    universal links or custom schemes, persist the click id, and attribute
    signups with identify(). No fingerprinting, no device identifiers.
  DESC
  s.homepage         = "https://github.com/rajgupttaa/sentalong-swift"
  s.license          = { :type => "MIT", :file => "LICENSE" }
  s.author           = { "Sentalong" => "noreply@sentalong.com" }
  s.source           = { :git => "https://github.com/rajgupttaa/sentalong-swift.git", :tag => s.version.to_s }
  s.swift_version    = "5.9"
  s.ios.deployment_target  = "13.0"
  s.osx.deployment_target  = "10.15"
  s.source_files     = "Sources/Sentalong/**/*.swift"
end
