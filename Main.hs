{-# LANGUAGE BlockArguments      #-}
{-# LANGUAGE MultilineStrings    #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings   #-}
{-# LANGUAGE RecordWildCards     #-}

{-|
Module      : Main
Description : A simple cli tool to check the status of the AUR.

This module provides a command-line interface to check whether the AUR is
online. It supports both human-readable and JSON output formats, with an
optional verbose mode for more detailed information.
-}
module Main where

import Control.Exception          qualified as Exc
import Control.Monad              qualified as Monad
import Data.Aeson                 qualified as Aeson
import Data.Aeson.Key             qualified as Aeson
import Data.ByteString.Lazy.Char8 qualified as LBS
import Data.CaseInsensitive       qualified as CI
import Data.Maybe                 qualified as Maybe
import Data.Text                  qualified as Text
import Data.Text.Encoding         qualified as Text
import Network.HTTP.Simple        qualified as Http
import Network.HTTP.Types.Status  qualified as Http
import Options.Applicative        qualified as Opt
import System.Console.ANSI        qualified as Ansi
import Text.Printf                qualified as Printf

import Data.Aeson    ((.=))
import Data.Function ((&))


-- | The base URL for the Arch User Repository.
url :: String
url =
    "https://aur.archlinux.org"
    -- "https://github.com"   -- for testing


-- | Prints a message to the console in a specific color and then resets the
-- terminal color. This is used for color-coding the output messages (e.g.,
-- green for success, red for failure).
printColored :: Ansi.Color -> String -> IO ()
printColored color msg = do
    Ansi.setSGR [Ansi.SetColor Ansi.Foreground Ansi.Vivid color]
    putStrLn msg
    Ansi.setSGR [Ansi.Reset]


-- | Data type to hold the command-line options.
-- These options are parsed from the command-line arguments provided by the
-- user.
data Options = Options
    { verbose :: Bool -- ^ Enable verbose output for more details.
    , json    :: Bool -- ^ Enable JSON output for machine-readable format.
    }


-- | Represents the status of the check. This is used to determine the output
-- message and color.
data ResultStatus
    = StatusError   -- ^ An error occurred during the check (e.g., network error).
    | StatusUp      -- ^ The AUR is online and responding with a success status code.
    | StatusDown    -- ^ The AUR is responding with a client or server error status code.
    | StatusUnknown -- ^ The status could not be determined.
    deriving (Show, Eq)


-- | Canonical data type to hold the result of the check.
-- Fields for verbose/error output are optional ('Maybe') because they are not
-- always present.
data CheckResult = CheckResult
    { resultStatus    :: ResultStatus               -- ^ The status of the check.
    , resultCode      :: Int                        -- ^ The HTTP status code returned by the server.
    , resultErrorMsg  :: Maybe Text.Text            -- ^ An error message if an exception occurred.
    , responseStatus  :: Maybe Http.Status          -- ^ The full HTTP status from the response.
    , responseHeaders :: Maybe Http.ResponseHeaders -- ^ The HTTP response headers.
    }


-- | Creates a 'CheckResult' for an error case.
-- This is used when a network exception occurs.
mkCheckError :: Maybe Text.Text -> CheckResult
mkCheckError msg = CheckResult
    { resultStatus    = StatusError
    , resultCode      = 0 -- 0 is the designated code for network errors
    , resultErrorMsg  = msg
    , responseStatus  = Nothing
    , responseHeaders = Nothing
    }


-- | Creates a 'CheckResult' from a successful HTTP response.
mkCheckResult :: ResultStatus -> Int -> Http.Response a -> CheckResult
mkCheckResult st cd resp = CheckResult
    { resultStatus    = st
    , resultCode      = cd
    , resultErrorMsg  = Nothing
    , responseStatus  = Just $ Http.getResponseStatus resp
    , responseHeaders = Just $ Http.getResponseHeaders resp
    }


-- | Pure function to convert HTTP Headers (which are 'CI.CI ByteString') into
-- an Aeson 'Aeson.Object'. This is used for the JSON output in verbose mode.
httpHeadersToObject :: Http.ResponseHeaders -> Aeson.Value
httpHeadersToObject headers =
    Aeson.object $ map headerToPair headers
  where
    headerToPair (hName, hValue) =
        let key = Aeson.fromText (Text.decodeUtf8 (CI.original hName))
            val = Aeson.String (Text.decodeUtf8 hValue)
         in key .= val


-- | Converts 'ResultStatus' to a JSON string.
resultStatusToJson :: ResultStatus -> Aeson.Value
resultStatusToJson = \case
    StatusDown    -> Aeson.String "down"
    StatusUp      -> Aeson.String "up"
    StatusError   -> Aeson.String "error"
    StatusUnknown -> Aeson.String "unknown"


-- | Pure function to convert the 'CheckResult' into the required
-- 'Aeson.Value'. It conditionally includes verbose fields based on the
-- 'Options'.
resultToJson :: Options -> CheckResult -> Aeson.Value
resultToJson opts CheckResult{..}
    | verbose opts = Aeson.object $ baseFields ++ verboseFields
    | otherwise    = Aeson.object   baseFields
  where
    baseFields =
        [ "status"    .= resultStatusToJson resultStatus
        , "http_code" .= resultCode
        ]

    verboseFields = concat
        [ prepare "response_status"  responseStatus  (Text.pack . show)
        , prepare "error_message"    resultErrorMsg  id
        , prepare "response_headers" responseHeaders httpHeadersToObject
        ]

    -- Helper function to conditionally add a field to the JSON object.
    prepare k v vf = v & maybe [] \t -> [k .= vf t]


-- | Parser for the command-line options using 'optparse-applicative'.
optionsParser :: Opt.Parser Options
optionsParser = Options
    <$> Opt.switch
        (  Opt.long "verbose"
        <> Opt.short 'v'
        <> Opt.help "Enable verbose output" )
    <*> Opt.switch
        (  Opt.long "json"
        <> Opt.short 'j'
        <> Opt.help "Enable JSON output" )


-- | Phase 1: Executes the HTTP HEAD request and returns a pure 'CheckResult'.
-- This function handles network exceptions and processes the HTTP response.
fetchAurStatus :: IO CheckResult
fetchAurStatus = do
    initReq   <- Http.parseRequest $ "HEAD " ++ url
    eResponse <- Exc.try @Exc.SomeException (Http.httpNoBody initReq)
    eResponse & \case
        Left ex -> ex &show
                      &Text.pack
                      &pure
                      &mkCheckError
                      &pure
        Right response -> do
            let code       = Http.statusCode $ Http.getResponseStatus response
                statusText = if code >= 200 && code < 400 then StatusUp else StatusDown
            pure $ mkCheckResult statusText code response


-- | Phase 2: Handles the final output, printing to the console in either
-- human-readable format with colors or in JSON format.
outputResult :: Options -> CheckResult -> IO ()
outputResult opts res@CheckResult{..} =
    if json opts
    then LBS.putStrLn . Aeson.encode $ resultToJson opts res
    else resultStatus & \case
        StatusError -> do
            printColored Ansi.Red $
                "Failed to connect to AUR (Network error): "
                ++ Text.unpack
                    (Maybe.fromMaybe "(no error message)" resultErrorMsg)
            printColored Ansi.Red "AUR is down or unreachable."
        StatusUp -> do
            verboseHeader opts res
            printColored Ansi.Green $ Printf.printf
                "AUR is up and running (HTTP status: %d)."
                resultCode
        StatusDown -> do
            verboseHeader opts res
            printColored Ansi.Red $ Printf.printf
                "AUR is down or unreachable (HTTP status: %d)."
                resultCode
        StatusUnknown ->
            printColored Ansi.Yellow "Unknown status computed."


-- | Prints the verbose header if the verbose option is enabled.
-- This includes the full HTTP status and response headers.
verboseHeader :: Options -> CheckResult -> IO ()
verboseHeader Options{verbose} CheckResult{responseStatus, responseHeaders} =
    Monad.when verbose do
        print responseStatus
        print responseHeaders
        putStrLn "-------"


-- | Main execution logic that ties everything together.
-- It first checks the status and then outputs the result based on the
-- provided options.
checkAurStatus :: Options -> IO ()
checkAurStatus opts = do
    Monad.when (opts.verbose && not opts.json) do
        Printf.printf """
            Verbose mode enabled.
            Checking status of: %s
            -------

            """
            url
    result <- fetchAurStatus
    outputResult opts result


-- | The main entry point of the program.
-- It parses command-line arguments and then calls the main logic.
main :: IO ()
main = do
    let cli =  Opt.fullDesc
            <> Opt.progDesc "Check if the Arch User Repository (AUR) is online."
            <> Opt.header   "cekaur - a simple AUR status checker"
    opts <- Opt.execParser $
            Opt.info (optionsParser Opt.<**> Opt.helper) cli
    checkAurStatus opts
