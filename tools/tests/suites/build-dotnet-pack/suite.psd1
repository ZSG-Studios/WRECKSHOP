@{
    Name = 'build-dotnet-pack'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'bundle-encodes-the-envelope-byte-for-byte'; File = 'cases/bundle-encodes-the-envelope-byte-for-byte.ps1' }
        @{ Id = 'bundle-refuses-what-the-loader-would-refuse'; File = 'cases/bundle-refuses-what-the-loader-would-refuse.ps1' }
        @{ Id = 'bundle-refuses-an-oversized-bundle'; File = 'cases/bundle-refuses-an-oversized-bundle.ps1' }
        @{ Id = 'check-accepts-the-whole-mono-abi'; File = 'cases/check-accepts-the-whole-mono-abi.ps1' }
        @{ Id = 'check-refuses-a-missing-export'; File = 'cases/check-refuses-a-missing-export.ps1' }
        @{ Id = 'check-refuses-an-extra-export'; File = 'cases/check-refuses-an-extra-export.ps1' }
        @{ Id = 'check-refuses-a-wrong-export-signature'; File = 'cases/check-refuses-a-wrong-export-signature.ps1' }
        @{ Id = 'check-refuses-a-wrong-import'; File = 'cases/check-refuses-a-wrong-import.ps1' }
        @{ Id = 'check-refuses-wrong-memory-limits'; File = 'cases/check-refuses-wrong-memory-limits.ps1' }
        @{ Id = 'check-refuses-a-start-function'; File = 'cases/check-refuses-a-start-function.ps1' }
        @{ Id = 'check-refuses-a-missing-changed-or-reordered-framework'; File = 'cases/check-refuses-a-missing-changed-or-reordered-framework.ps1' }
        @{ Id = 'check-refuses-truncated-and-oversized-modules'; File = 'cases/check-refuses-truncated-and-oversized-modules.ps1' }
        @{ Id = 'check-escapes-a-name-from-the-input'; File = 'cases/check-escapes-a-name-from-the-input.ps1' }
        @{ Id = 'check-accepts-the-matching-bundle'; File = 'cases/check-accepts-the-matching-bundle.ps1' }
        @{ Id = 'check-refuses-a-missing-changed-or-reordered-assembly'; File = 'cases/check-refuses-a-missing-changed-or-reordered-assembly.ps1' }
        @{ Id = 'check-refuses-a-truncated-bundle'; File = 'cases/check-refuses-a-truncated-bundle.ps1' }
        @{ Id = 'check-refuses-a-wrong-tag-version-and-padding'; File = 'cases/check-refuses-a-wrong-tag-version-and-padding.ps1' }
        @{ Id = 'check-refuses-an-oversized-bundle'; File = 'cases/check-refuses-an-oversized-bundle.ps1' }
        @{ Id = 'image-packs-a-small-module-to-the-expected-bytes'; File = 'cases/image-packs-a-small-module-to-the-expected-bytes.ps1' }
        @{ Id = 'image-updates-an-existing-data-count'; File = 'cases/image-updates-an-existing-data-count.ps1' }
        @{ Id = 'image-refuses-another-import-count'; File = 'cases/image-refuses-another-import-count.ps1' }
        @{ Id = 'image-refuses-a-missing-marker'; File = 'cases/image-refuses-a-missing-marker.ps1' }
        @{ Id = 'image-refuses-a-marker-with-another-body'; File = 'cases/image-refuses-a-marker-with-another-body.ps1' }
        @{ Id = 'image-refuses-too-many-sections'; File = 'cases/image-refuses-too-many-sections.ps1' }
        @{ Id = 'image-refuses-truncated-and-foreign-files'; File = 'cases/image-refuses-truncated-and-foreign-files.ps1' }
        @{ Id = 'image-refuses-an-oversized-module'; File = 'cases/image-refuses-an-oversized-module.ps1' }
        @{ Id = 'image-accepts-only-plain-assembly-names'; File = 'cases/image-accepts-only-plain-assembly-names.ps1' }
        @{ Id = 'files-read-stops-past-the-limit'; File = 'cases/files-read-stops-past-the-limit.ps1' }
        @{ Id = 'files-lists-no-more-than-the-limit'; File = 'cases/files-lists-no-more-than-the-limit.ps1' }
        @{ Id = 'files-skips-a-link'; File = 'cases/files-skips-a-link.ps1' }
        @{ Id = 'output-removes-only-the-failed-output-it-created'; File = 'cases/output-removes-only-the-failed-output-it-created.ps1' }
        @{ Id = 'main-refuses-an-argument-that-is-not-unicode'; File = 'cases/main-refuses-an-argument-that-is-not-unicode.ps1' }
    )
}
