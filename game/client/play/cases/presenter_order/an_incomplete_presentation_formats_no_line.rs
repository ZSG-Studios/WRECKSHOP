#[test]
fn an_incomplete_presentation_formats_no_line() {
    let refused = |edit: fn(&mut PresenterReceipt)| {
        let mut receipt = original_a();
        edit(&mut receipt);
        assert_eq!(receipt.contact_denial_line(), None);
    };
    refused(|r| r.frequency = None);
    refused(|r| r.binding.attempt = 2);
    refused(|r| r.additional_baselines = 1);
    refused(|r| r.baseline.as_mut().unwrap().view_installed = false);
    refused(|r| r.first_offer.as_mut().unwrap().writer_returned = false);
    refused(|r| r.first_offer = None);

    let mut passive = original_b();
    passive.binding.script_sha256 = Some([7; 32]);
    assert_eq!(passive.contact_denial_line(), None);

    #[cfg(target_os = "windows")]
    {
        use crate::client::D29PresenterRun;

        let never_emit = |_: &str| -> Result<(), String> {
            panic!("unavailable evidence must not reach the recorder")
        };
        for receipt in [None, Some(original_a())] {
            let failed = D29PresenterRun {
                result: Err("original client failure".into()),
                receipt,
            };
            assert_eq!(
                failed.finish_contact_denial(never_emit).unwrap_err(),
                "original client failure"
            );
        }

        let missing = D29PresenterRun {
            result: Ok(()),
            receipt: None,
        };
        assert_eq!(
            missing.finish_contact_denial(never_emit).unwrap_err(),
            "D29 presenter receipt is missing"
        );

        let mut incomplete = original_a();
        incomplete.frequency = None;
        let ineligible = D29PresenterRun {
            result: Ok(()),
            receipt: Some(incomplete),
        };
        assert_eq!(
            ineligible.finish_contact_denial(never_emit).unwrap_err(),
            "D29 presenter receipt is incomplete or ineligible"
        );

        let run = D29PresenterRun {
            result: Ok(()),
            receipt: Some(original_a()),
        };
        assert_eq!(
            run.finish_contact_denial(|line| {
                assert_eq!(line, include_str!("presenter_a.txt"));
                Err("recorder write failed".into())
            })
            .unwrap_err(),
            "recorder write failed"
        );

        let mut emissions = 0;
        let run = D29PresenterRun {
            result: Ok(()),
            receipt: Some(original_b()),
        };
        assert_eq!(
            run.finish_contact_denial(|line| {
                assert_eq!(line, include_str!("presenter_b.txt"));
                emissions += 1;
                Ok(())
            }),
            Ok(())
        );
        assert_eq!(emissions, 1);
    }
}
