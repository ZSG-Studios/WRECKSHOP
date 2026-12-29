@{
    Name = 'native-rust-trial-server'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'impaired-release-order-and-copies-use-one-queue'; File = 'cases/impaired-release-order-and-copies-use-one-queue.ps1' }
        @{ Id = 'setup-has-one-native-callback-and-no-motion-stamp'; File = 'cases/setup-has-one-native-callback-and-no-motion-stamp.ps1' }
        @{ Id = 'zero-keeps-unavailable-motion-and-releases-once-at-source'; File = 'cases/zero-keeps-unavailable-motion-and-releases-once-at-source.ps1' }
        @{ Id = 'actual-retry-is-never-parked-as-an-authored-original'; File = 'cases/actual-retry-is-never-parked-as-an-authored-original.ps1' }
        @{ Id = 'independently-authored-motion-keeps-the-route-with-no-observation'; File = 'cases/independently-authored-motion-keeps-the-route-with-no-observation.ps1' }
        @{ Id = 'setup-invokes-the-ordinary-callback-once-without-trial-observation'; File = 'cases/setup-invokes-the-ordinary-callback-once-without-trial-observation.ps1' }
        @{ Id = 'missing-observation-does-not-suppress-authored-release'; File = 'cases/missing-observation-does-not-suppress-authored-release.ps1' }
        @{ Id = 'unavailable-raw-keeps-actual-owned-input-and-callback'; File = 'cases/unavailable-raw-keeps-actual-owned-input-and-callback.ps1' }
    )
}
