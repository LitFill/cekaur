{-# LANGUAGE OverloadedStrings #-}

import Network.HTTP.Simple
import Options.Applicative
import System.Console.ANSI

import Control.Exception         (SomeException, try)
import Control.Monad             (when)
import Data.Aeson                (ToJSON, encode, object, toJSON, (.=))
import Data.Text                 (Text)
import Network.HTTP.Types.Status (statusCode)

import Data.ByteString.Lazy.Char8 qualified as LBS
import Data.Text                  qualified as T

-- | Prints a message in a specific color and then resets.
printColored :: Color -> String -> IO ()
printColored color msg = do
    setSGR [SetColor Foreground Vivid color]
    putStrLn msg
    setSGR [Reset]

-- Data type to hold command-line options
data Options = Options
    { verbose :: Bool
    , json :: Bool
    }

-- Data type for JSON output
data AurStatus = AurStatus
    { status :: Text
    , httpCode :: Int
    }

-- Aeson instance for AurStatus
instance ToJSON AurStatus where
    toJSON (AurStatus st code) =
        object ["status" .= st, "http_code" .= code]

-- Parser for command-line options
optionsParser :: Parser Options
optionsParser = Options
        <$> switch
            (  long "verbose"
            <> short 'v'
            <> help "Enable verbose output")
        <*> switch
            (  long "json"
            <> short 'j'
            <> help "Enable JSON output")

-- Function to perform the check
checkAurStatus :: Options -> IO ()
checkAurStatus opts = do
    let url = "https://aur.archlinux.org"

    when (verbose opts && not (json opts)) $ do
        putStrLn "Verbose mode enabled."
        putStrLn $ "Checking status of: " ++ url
        putStrLn "---"

    initReq <- parseRequest $ "HEAD " ++ url
    eResponse <- try @SomeException (httpNoBody initReq)

    case eResponse of
        Left ex -> do
            let statusText = "error"
                code = 0
                errorMsg = "Failed to connect to AUR: " ++ show ex
            if json opts
                then LBS.putStrLn $ encode (AurStatus (T.pack statusText) code)
                else do
                    printColored Red errorMsg
                    printColored Red "AUR is down or unreachable (Network error)."
        Right response -> do
            let code = statusCode $ getResponseStatus response
                statusText = if code >= 200 && code < 400 then "up" else "down"

            if json opts
                then LBS.putStrLn $ encode (AurStatus (T.pack statusText) code)
                else do
                    when (verbose opts) $ do
                        print $ getResponseStatus response
                        print $ getResponseHeaders response
                        putStrLn "---"

                    if statusText == "up"
                        then printColored Green $
                            "AUR is up and running (HTTP status: " ++ show code ++ ")."
                        else printColored Red $
                            "AUR is down or unreachable (HTTP status: " ++ show code ++ ")."

main :: IO ()
main = do
    let cli =  fullDesc
            <> progDesc "Check if the Arch User Repository (AUR) is online."
            <> header "cekaur - a simple AUR status checker"
    opts <- execParser $ info (optionsParser <**> helper) cli
    checkAurStatus opts
