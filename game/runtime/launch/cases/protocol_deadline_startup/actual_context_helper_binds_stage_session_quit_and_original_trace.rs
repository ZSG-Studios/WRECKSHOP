    #[test]
    fn actual_context_helper_binds_stage_session_quit_and_original_trace() {
        // Synthetic lexical operands; none is opened or created.
        let root=PathBuf::from(r"C:\ws310-typed-fixture");
        let cwd=root.join(".data/testing/experiences/movement/multiplayer").join(STAGE).join("stage/movement");
        let original=root.join(".data/validation/launch/11111111-1111-4111-8111-111111111111");
        let session=original.join("connection-work/.data/tmp/connect-live-0123456789abcdef0123456789abcdef");
        let trace=original.join("Host.trace.jsonl");let quit=session.join("Host.quit");
        let bound=derive_context(&session,&cwd,&trace,&quit,STAGE).expect("lexical context");
        assert_eq!(bound.stage_root,cwd.parent().expect("stage").parent().expect("run"));
        assert_eq!(bound.owned_root,original);assert_eq!(bound.host_trace,trace);
        assert!(derive_context(&session,&cwd,&trace,&quit,"other-run").is_err());
        assert!(derive_context(&session,&cwd.with_file_name("blank"),&trace,&quit,STAGE).is_err());
        assert!(derive_context(&session,&cwd,Path::new("Host.trace.jsonl"),&quit,STAGE).is_err());
        assert!(derive_context(&session,&cwd,&trace.with_file_name("A.trace.jsonl"),&quit,STAGE).is_err());
        assert!(derive_context(&session,&cwd,&trace,&quit.with_file_name("A.quit"),STAGE).is_err());
        let other=original.with_file_name("22222222-2222-4222-8222-222222222222");
        assert!(derive_context(&session,&cwd,&other.join("Host.trace.jsonl"),&quit,STAGE).is_err());
        let malformed=session.with_file_name("connect-live-not-an-original");
        assert!(derive_context(&malformed,&cwd,&trace,&malformed.join("Host.quit"),STAGE).is_err());
        let crossed=other.join("connection-work/.data/tmp/connect-live-0123456789abcdef0123456789abcdef");
        assert!(derive_context(&crossed,&cwd,&trace,&crossed.join("Host.quit"),STAGE).is_err());
    }
