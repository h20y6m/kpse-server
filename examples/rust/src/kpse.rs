use serde_json::{Value, json};
use std::error;
use std::ffi::OsStr;
use std::fmt;
use std::io;
use std::io::{BufRead, BufReader, BufWriter, Write};
use std::path::PathBuf;
use std::process::{Child, ChildStdin, ChildStdout, Command, Stdio};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

// for DEBUG

static DEBUG: AtomicBool = AtomicBool::new(false);

pub fn set_debug(debug: bool) {
    DEBUG.store(debug, Ordering::Relaxed);
}

macro_rules! debugln {
    ($($arg:tt)*) => {
        if DEBUG.load(Ordering::Relaxed) {
            eprintln!("kpse-client: debug: {}", format_args!($($arg)*));
        }
    };
}

// Result

pub type Result<T> = std::result::Result<T, Error>;

#[derive(Debug)]
pub enum KpseServer<'a> {
    Program(&'a str),
    ProgramWithArg(&'a str, &'a str),
    ProgramWithArgs(&'a str, &'a [&'a str]),
}

const DEFAULT_SERVER: KpseServer = KpseServer::Program("kpse-server");

pub struct KpseClient {
    rpc: Mutex<RpcClient>,
}

impl KpseClient {
    pub fn new(progname: &str) -> Result<Self> {
        Self::with_server(progname, &DEFAULT_SERVER)
    }
    pub fn with_server(progname: &str, server: &KpseServer) -> Result<Self> {
        let mut rpc = match *server {
            KpseServer::Program(program) => RpcClient::new(program, ["-progname", progname])?,
            KpseServer::ProgramWithArg(program, arg) => {
                RpcClient::new(program, [arg, "-progname", progname])?
            }
            KpseServer::ProgramWithArgs(program, args) => {
                RpcClient::new(program, [args, &["-progname", progname]].concat())?
            }
        };

        let _ = rpc.request("ping", None)?;

        let clinet = Self {
            rpc: Mutex::new(rpc),
        };

        Ok(clinet)
    }

    pub fn find_file(&self, filename: &str) -> Result<Option<PathBuf>> {
        self.find_file_impl(json!({
            "filename": filename,
        }))
    }

    pub fn find_file_with_ftype(&self, filename: &str, ftype: &str) -> Result<Option<PathBuf>> {
        self.find_file_impl(json!({
            "filename": filename,
            "ftype": ftype,
        }))
    }

    pub fn find_file_with_mustexist(
        &self,
        filename: &str,
        mustexist: bool,
    ) -> Result<Option<PathBuf>> {
        self.find_file_impl(json!({
            "filename": filename,
            "mustexist": mustexist,
        }))
    }

    pub fn find_file_with_ftype_mustexist(
        &self,
        filename: &str,
        ftype: &str,
        mustexist: bool,
    ) -> Result<Option<PathBuf>> {
        self.find_file_impl(json!({
            "filename": filename,
            "ftype": ftype,
            "mustexist": mustexist,
        }))
    }

    pub fn find_file_with_ftype_dpi(
        &self,
        filename: &str,
        ftype: &str,
        dpi: i32,
    ) -> Result<Option<PathBuf>> {
        self.find_file_impl(json!({
            "filename": filename,
            "ftype": ftype,
            "dpi": dpi,
        }))
    }

    fn find_file_impl(&self, params: Value) -> Result<Option<PathBuf>> {
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("find_file", Some(params))?
        };
        match result {
            Value::Null => Ok(None),
            Value::String(s) => Ok(Some(PathBuf::from(s))),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn lookup(&self, filename: &str, options: LookupOptions) -> Result<Vec<PathBuf>> {
        let params = json!({
            "filename": filename,
            "options": options.into_json(),
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("lookup", Some(params))?
        };
        match result {
            Value::Array(a) => a
                .into_iter()
                .map(|v| match v {
                    Value::String(s) => Ok(PathBuf::from(s)),
                    _ => return Err(Error::UnexpectedResultType),
                })
                .collect(),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn readable_file(&self, name: &str) -> Result<Option<PathBuf>> {
        let params = json!({
            "name": name,
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("readable_file", Some(params))?
        };
        match result {
            Value::Null => Ok(None),
            Value::String(s) => Ok(Some(PathBuf::from(s))),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn expand_path(&self, s: &str) -> Result<String> {
        let params = json!(s);
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("expand_path", Some(params))?
        };
        match result {
            Value::String(s) => Ok(s),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn expand_var(&self, s: &str) -> Result<String> {
        let params = json!(s);
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("expand_var", Some(params))?
        };
        match result {
            Value::String(s) => Ok(s),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn expand_braces(&self, s: &str) -> Result<String> {
        let params = json!(s);
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("expand_braces", Some(params))?
        };
        match result {
            Value::String(s) => Ok(s),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn in_name_ok(&self, fname: &str) -> Result<bool> {
        let params = json!({
            "fname": fname,
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("in_name_ok", Some(params))?
        };
        match result {
            Value::Bool(b) => Ok(b),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn in_name_ok_silent_extended(&self, fname: &str) -> Result<bool> {
        let params = json!({
            "fname": fname,
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("in_name_ok_silent_extended", Some(params))?
        };
        match result {
            Value::Bool(b) => Ok(b),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn out_name_ok(&self, fname: &str) -> Result<bool> {
        let params = json!({
            "fname": fname,
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("out_name_ok", Some(params))?
        };
        match result {
            Value::Bool(b) => Ok(b),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn out_name_ok_silent_extended(&self, fname: &str) -> Result<bool> {
        let params = json!({
            "fname": fname,
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("out_name_ok_silent_extended", Some(params))?
        };
        match result {
            Value::Bool(b) => Ok(b),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn show_path(&self, ftype: &str) -> Result<String> {
        let params = json!({
            "ftype": ftype,
        });
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("show_path", Some(params))?
        };
        match result {
            Value::String(s) => Ok(s),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn var_value(&self, s: &str) -> Result<Option<String>> {
        let params = json!(s);
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("var_value", Some(params))?
        };
        match result {
            Value::Null => Ok(None),
            Value::String(s) => Ok(Some(s)),
            _ => Err(Error::UnexpectedResultType),
        }
    }

    pub fn version(&self) -> Result<String> {
        let result = {
            let mut rpc = self.rpc.lock().unwrap();
            rpc.request("version", None)?
        };
        match result {
            Value::String(s) => Ok(s),
            _ => Err(Error::UnexpectedResultType),
        }
    }
}

#[derive(Debug, Clone, Default)]
pub struct LookupOptions {
    pub debug: Option<i32>,
    pub format: Option<String>,
    pub dpi: Option<i32>,
    pub path: Option<String>,
    pub all: Option<bool>,
    pub mustexist: Option<bool>,
    pub mktexpk: Option<bool>,
    pub mktextex: Option<bool>,
    pub mktexmf: Option<bool>,
    pub subdir: Option<Vec<String>>,
}

impl LookupOptions {
    pub fn new() -> Self {
        Default::default()
    }
    pub fn debug(mut self, debug: i32) -> Self {
        self.debug = Some(debug);
        self
    }
    pub fn format(mut self, format: String) -> Self {
        self.format = Some(format);
        self
    }
    pub fn dpi(mut self, dpi: i32) -> Self {
        self.dpi = Some(dpi);
        self
    }
    pub fn path(mut self, path: String) -> Self {
        self.path = Some(path);
        self
    }
    pub fn all(mut self, all: bool) -> Self {
        self.all = Some(all);
        self
    }
    pub fn mustexist(mut self, mustexist: bool) -> Self {
        self.mustexist = Some(mustexist);
        self
    }
    pub fn mktexpk(mut self, mktexpk: bool) -> Self {
        self.mktexpk = Some(mktexpk);
        self
    }
    pub fn mktextex(mut self, mktextex: bool) -> Self {
        self.mktextex = Some(mktextex);
        self
    }
    pub fn mktexmf(mut self, mktexmf: bool) -> Self {
        self.mktexmf = Some(mktexmf);
        self
    }
    pub fn subdir(mut self, subdir: Vec<String>) -> Self {
        self.subdir = Some(subdir);
        self
    }

    fn into_json(self) -> Value {
        let mut options = json!({});
        if let Some(debug) = self.debug {
            options["debug"] = json!(debug);
        }
        if let Some(format) = self.format {
            options["format"] = json!(format);
        }
        if let Some(dpi) = self.dpi {
            options["dpi"] = json!(dpi);
        }
        if let Some(path) = self.path {
            options["path"] = json!(path);
        }
        if let Some(all) = self.all {
            options["all"] = json!(all);
        }
        if let Some(mustexist) = self.mustexist {
            options["mustexist"] = json!(mustexist);
        }
        if let Some(mktexpk) = self.mktexpk {
            options["mktexpk"] = json!(mktexpk);
        }
        if let Some(mktextex) = self.mktextex {
            options["mktextex"] = json!(mktextex);
        }
        if let Some(mktexmf) = self.mktexmf {
            options["mktexmf"] = json!(mktexmf);
        }
        if let Some(subdir) = self.subdir {
            options["subdir"] = json!(subdir);
        }
        options
    }
}

struct RpcClient {
    child: Child,
    stdin: BufWriter<ChildStdin>,
    stdout: BufReader<ChildStdout>,
    id: u64,
}

impl RpcClient {
    fn new<S: AsRef<OsStr>, I>(program: S, args: I) -> Result<Self>
    where
        I: IntoIterator<Item = S>,
    {
        let mut child = Command::new(program)
            .args(args)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::inherit())
            .spawn()?;

        let stdin = child
            .stdin
            .take()
            .ok_or(io::Error::other("stdin unavailable"))?;
        let stdout = child
            .stdout
            .take()
            .ok_or(io::Error::other("stdout unavailable"))?;

        Ok(Self {
            child,
            stdin: BufWriter::new(stdin),
            stdout: BufReader::new(stdout),
            id: 0,
        })
    }

    fn request(&mut self, method: &str, params: Option<Value>) -> Result<Value> {
        if self.child.try_wait()?.is_some() {
            return Err(Error::Terminated);
        }

        self.id += 1;
        let request_id = self.id.to_string();

        let mut request = json!({
            "jsonrpc": "2.0",
            "id": request_id,
            "method": method,
        });
        if let Some(params) = params {
            request["params"] = params;
        }

        let send_line = serde_json::to_string(&request)?;

        debugln!("--> {}", send_line);

        writeln!(self.stdin, "{}", send_line)?;
        self.stdin.flush()?;

        let mut recv_line = String::new();
        let n = self.stdout.read_line(&mut recv_line)?;

        if n == 0 {
            return Err(Error::Terminated);
        }

        debugln!("<-- {}", recv_line.trim_end());

        let response: Value = serde_json::from_str(&recv_line)?;
        let mut response = if let Value::Object(response) = response {
            response
        } else {
            return Err(Error::InvalidResponse);
        };

        if response.get("jsonrpc").ok_or(Error::InvalidResponse)? != &json!("2.0") {
            return Err(Error::InvalidResponse);
        }

        if response.get("id").ok_or(Error::InvalidResponse)? != &json!(request_id) {
            return Err(Error::IdMismatch);
        }

        let result = response.remove("result");
        let error = response.remove("error");

        // Either the result member or error member MUST be included,
        // but both members MUST NOT be included.
        if result.is_some() == error.is_some() {
            return Err(Error::InvalidResponse);
        }

        if let Some(result) = result {
            return Ok(result);
        }

        if let Some(error) = error {
            let mut error = if let Value::Object(error) = error {
                error
            } else {
                return Err(Error::InvalidResponse);
            };

            let code = error
                .get("code")
                .and_then(Value::as_i64)
                .ok_or(Error::InvalidResponse)?;

            let message = if let Some(Value::String(message)) = error.remove("message") {
                message
            } else {
                return Err(Error::InvalidResponse);
            };

            let data = error.remove("data");

            return Err(RpcError {
                code,
                message,
                data,
            }
            .into());
        }

        Err(Error::InvalidResponse)
    }
}

#[derive(Debug)]
pub struct RpcError {
    pub code: i64,
    pub message: String,
    pub data: Option<Value>,
}

#[derive(Debug)]
pub enum Error {
    Io(io::Error),
    Json(serde_json::Error),
    Rpc(RpcError),
    Terminated,
    IdMismatch,
    InvalidResponse,
    MissingResult,
    UnexpectedResultType,
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Error::Io(e) => write!(f, "I/O error: {}", e),
            Error::Json(e) => write!(f, "JSON parse error: {}", e),
            Error::Rpc(e) => write!(f, "RPC error: {:?}", e),
            Error::Terminated => write!(f, "kpse-server terminated"),
            Error::InvalidResponse => write!(f, "wrong JSON-RPC response"),
            Error::IdMismatch => write!(f, "JSON-RPC ID mismatch"),
            Error::MissingResult => write!(f, "missing JSON-RPC result"),
            Error::UnexpectedResultType => write!(f, "unexpected result type"),
        }
    }
}

impl error::Error for Error {
    fn source(&self) -> Option<&(dyn error::Error + 'static)> {
        match self {
            Error::Io(e) => Some(e),
            Error::Json(e) => Some(e),
            Error::Rpc(_) => None,
            Error::Terminated => None,
            Error::InvalidResponse => None,
            Error::IdMismatch => None,
            Error::MissingResult => None,
            Error::UnexpectedResultType => None,
        }
    }
}

impl From<io::Error> for Error {
    fn from(err: io::Error) -> Self {
        Error::Io(err)
    }
}

impl From<serde_json::Error> for Error {
    fn from(err: serde_json::Error) -> Self {
        Error::Json(err)
    }
}

impl From<RpcError> for Error {
    fn from(err: RpcError) -> Self {
        Error::Rpc(err)
    }
}
