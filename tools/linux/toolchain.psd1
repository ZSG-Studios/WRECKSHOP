# Linux x64 GNU CPU/headless inputs. URLs identify exact release assets.
@{
    Target = 'x86_64-unknown-linux-gnu'
    RustVersion = '1.101.0'
    RustManifest = 'https://static.rust-lang.org/dist/2026-12-24/channel-rust-1.101.0.toml'
    RustManifestSha256 = 'b750ac42a1da37e4f7cb272b27926dccfd7832a5c502ec5706a4bb9c6e1f441f'
    Archives = @{
        rustc = @{
            Url = 'https://static.rust-lang.org/dist/2026-12-24/rustc-1.101.0-x86_64-unknown-linux-gnu.tar.xz'
            Sha256 = 'e4b015cbd2cc8abd44ab79e97f813e9f6053069ef1cb3093829d2f25e1a6baed'
        }
        cargo = @{
            Url = 'https://static.rust-lang.org/dist/2026-12-24/cargo-1.101.0-x86_64-unknown-linux-gnu.tar.xz'
            Sha256 = '3e345d27736d3fd84da125f6d9023c493bceaa3a8a6d5007cb3988a28fbca20e'
        }
        'native-std' = @{
            Url = 'https://static.rust-lang.org/dist/2026-12-24/rust-std-1.101.0-x86_64-unknown-linux-gnu.tar.xz'
            Sha256 = '6114df92459b012144a6cdefd7779549344a115cb145d55541a51cba7719b3b4'
        }
        'wasm-std' = @{
            Url = 'https://static.rust-lang.org/dist/2026-12-24/rust-std-1.101.0-wasm32-unknown-unknown.tar.xz'
            Sha256 = '1ab16d107993f17138ce172dcb414fa9d382b05e937e6467847008dff3bf801a'
        }
        pwsh = @{
            Url = 'https://github.com/PowerShell/PowerShell/releases/download/v7.6.0/powershell-7.6.0-linux-x64.tar.gz'
            Sha256 = '04517472cf57d7f9cbd93897da9bed467c73ca6063c29d7655ebc20aa1d6023f'
        }
        xmake = @{
            Url = 'https://github.com/xmake-io/xmake/releases/download/v3.1.3/xmake-bundle-v3.1.3.linux.x86_64'
            Sha256 = '7bafe5bfde5cd57bc961c4fd6fe1b8bc20b349ee02cdbc9b45d63f44daa621af'
        }
    }
}
