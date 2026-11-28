use std::{io, path::PathBuf, time::Instant};

pub mod kpse;

fn main() {
    // kpse::set_debug(true);

    let server = kpse::KpseServer::ProgramWithArg("texlua", "./kpse-server.lua");

    println!("=== TEST 1 ===");
    {
        let kpse = kpse::KpseClient::with_server("kpsewhich", &server).unwrap();

        println!("kpse version: {}", kpse.version().unwrap());
        println!("{:?}", kpse.find_file("article.cls").unwrap());
        println!("{:?}", kpse.find_file("cmr10.tfm").unwrap());
        println!(
            "{:?}",
            kpse.find_file_with_ftype("cmr10.tfm", "tfm").unwrap()
        );
        println!("{:?}", kpse.find_file_with_ftype("cmr10", "tfm").unwrap());
        println!(
            "{:?}",
            kpse.lookup("article.cls", kpse::LookupOptions::new().all(true))
                .unwrap()
        );
    }

    println!("=== TEST 2: progname=uplatex-dev ===");
    {
        let kpse = kpse::KpseClient::with_server("uplatex-dev", &server).unwrap();

        println!("{:?}", kpse.find_file("article.cls").unwrap());
        println!(
            "{:?}",
            kpse.lookup("article.cls", kpse::LookupOptions::new().all(true))
                .unwrap()
        );
    }

    let mut fonts = Vec::new();
    for u in ["", "u"] {
        for b in ["", "b"] {
            for z in ["", "z"] {
                for v in ["", "-v"] {
                    fonts.push(format!("{u}{b}{z}jlreq{v}"));
                }
            }
        }
    }
    for u in ["", "up"] {
        for (e, n) in [
            ("nml", ""),
            ("nml", "n"),
            ("exp", ""),
            ("exp", "n"),
            ("ruby", ""),
        ] {
            for f in ["minl", "minr", "minb", "gothr", "gothb", "gotheb", "mgothr"] {
                for v in ["-h", "-v"] {
                    fonts.push(format!("{u}{e}{f}{n}{v}"));
                }
            }
        }
    }

    println!("=== PERF 1: kpse-server ===");
    let mut result1 = Vec::new();
    {
        let start = Instant::now();
        let kpse = kpse::KpseClient::with_server("kpsewhich", &server).unwrap();

        for font in fonts.iter() {
            result1.push(kpse.find_file_with_ftype(font, "tfm").unwrap());
            result1.push(kpse.find_file_with_ftype(font, "vf").unwrap());
        }

        let elapsed = start.elapsed();
        println!("elapsed: {} [s]", elapsed.as_secs_f64());
        let found = result1.iter().filter(|r| r.is_some()).count();
        let total = result1.len();
        println!("found {found}/{total}");
    }

    println!("=== PERF 2: run_kpsewhich ===");
    let mut result2 = Vec::new();
    {
        let start = Instant::now();

        for font in fonts.iter() {
            result2.push(run_kpsewhich(font, "tfm").unwrap());
            result2.push(run_kpsewhich(font, "vf").unwrap());
        }

        let elapsed = start.elapsed();
        println!("elapsed: {} [s]", elapsed.as_secs_f64());
        let found = result2.iter().filter(|r| r.is_some()).count();
        let total = result2.len();
        println!("found {found}/{total}");
    }
    println!("=== COMP ===");
    println!("{}", result1 == result2);
}

fn run_kpsewhich(name: &str, format: &str) -> io::Result<Option<PathBuf>> {
    let output = std::process::Command::new("kpsewhich")
        .args(["-format", format, name])
        .output()?;
    Ok(String::from_utf8_lossy(&output.stdout)
        .lines()
        .nth(0)
        .filter(|l| !l.is_empty())
        .map(|s| s.to_string().into()))
}
